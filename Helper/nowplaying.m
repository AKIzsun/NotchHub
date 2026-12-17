// Loaded by /usr/bin/perl, because macOS 15.4+ only lets system programs read now-playing info.
// Read-only: prints one JSON line per change. Exits when stdin closes, so it never outlives the app.
#import <Foundation/Foundation.h>
#include <dlfcn.h>

#define KEY(name) @"kMRMediaRemoteNowPlayingInfo" name

typedef void (*GetInfoFn)(dispatch_queue_t, void (^)(NSDictionary *));
typedef void (*GetPlayingFn)(dispatch_queue_t, void (^)(Boolean));
typedef void (*GetClientFn)(dispatch_queue_t, void (^)(id));
typedef NSString *(*BundleIDFn)(id);

static dispatch_queue_t queue;
static GetInfoFn getInfo;
static GetPlayingFn getPlaying;
static GetClientFn getClient;
static BundleIDFn clientBundleID, clientParentBundleID;
static NSString *sentArtKey;
static NSData *sentArt;
static NSData *lastLine;
static NSUInteger generation;

static void emit(NSDictionary *object) {
    NSData *json = [NSJSONSerialization dataWithJSONObject:object options:NSJSONWritingSortedKeys error:nil];
    if (!json || [json isEqual:lastLine]) return;
    lastLine = json;
    fwrite(json.bytes, 1, json.length, stdout);
    fputc('\n', stdout);
    fflush(stdout);
}

static void putNumber(NSMutableDictionary *out, NSString *name, id value) {
    if ([value isKindOfClass:NSNumber.class] && isfinite([value doubleValue])) out[name] = value;
}

static void fetch(void) {
    getInfo(queue, ^(NSDictionary *info) {
        if (info.count == 0) {
            sentArtKey = nil;
            sentArt = nil;
            emit(@{@"active": @NO});
            return;
        }
        getPlaying(queue, ^(Boolean playing) {
            getClient(queue, ^(id client) {
                NSMutableDictionary *out = [@{@"active": @YES, @"playing": playing ? @YES : @NO} mutableCopy];
                NSString *title = [info[KEY("Title")] description] ?: @"";
                NSString *artist = [info[KEY("Artist")] description] ?: @"";
                NSString *album = [info[KEY("Album")] description] ?: @"";
                out[@"title"] = title;
                out[@"artist"] = artist;
                putNumber(out, @"duration", info[KEY("Duration")]);
                putNumber(out, @"elapsed", info[KEY("ElapsedTime")]);
                putNumber(out, @"rate", info[KEY("PlaybackRate")]);
                NSDate *stamp = info[KEY("Timestamp")];
                if ([stamp isKindOfClass:NSDate.class]) out[@"timestamp"] = @(stamp.timeIntervalSince1970);
                if (client) {
                    NSString *bundle = clientParentBundleID ? clientParentBundleID(client) : nil;
                    if (!bundle && clientBundleID) bundle = clientBundleID(client);
                    if (bundle) out[@"bundleID"] = bundle;
                }
                NSString *key = [@[title, artist, album] componentsJoinedByString:@"\n"];
                out[@"artKey"] = key;
                NSData *art = info[KEY("ArtworkData")];
                if ([art isKindOfClass:NSData.class] && art.length > 0 &&
                    !([key isEqual:sentArtKey] && [art isEqual:sentArt])) {
                    sentArtKey = key;
                    sentArt = art;
                    out[@"art"] = [art base64EncodedStringWithOptions:0];
                }
                emit(out);
            });
        });
    });
}

// One change arrives as many notifications. Wait for them to settle, then look again for late artwork.
static void changed(void) {
    NSUInteger mine = ++generation;
    for (NSNumber *delay in @[@0.12, @0.7, @2.0]) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(delay.doubleValue * NSEC_PER_SEC)), queue, ^{
            if (mine == generation) fetch();
        });
    }
}

__attribute__((visibility("default"))) void nowplaying_main(void *perl, void *cv) {
    @autoreleasepool {
        void *mr = dlopen("/System/Library/PrivateFrameworks/MediaRemote.framework/MediaRemote", RTLD_NOW);
        if (!mr) exit(3);
        getInfo = (GetInfoFn)dlsym(mr, "MRMediaRemoteGetNowPlayingInfo");
        getPlaying = (GetPlayingFn)dlsym(mr, "MRMediaRemoteGetNowPlayingApplicationIsPlaying");
        getClient = (GetClientFn)dlsym(mr, "MRMediaRemoteGetNowPlayingClient");
        clientBundleID = (BundleIDFn)dlsym(mr, "MRNowPlayingClientGetBundleIdentifier");
        clientParentBundleID = (BundleIDFn)dlsym(mr, "MRNowPlayingClientGetParentAppBundleIdentifier");
        void (*registerFn)(dispatch_queue_t) = dlsym(mr, "MRMediaRemoteRegisterForNowPlayingNotifications");
        if (!getInfo || !getPlaying || !getClient || !registerFn) exit(3);

        queue = dispatch_queue_create("nowplaying", DISPATCH_QUEUE_SERIAL);
        dispatch_source_t input = dispatch_source_create(DISPATCH_SOURCE_TYPE_READ, STDIN_FILENO, 0, queue);
        dispatch_source_set_event_handler(input, ^{
            char buffer[64];
            if (read(STDIN_FILENO, buffer, sizeof buffer) <= 0) exit(0);
        });
        dispatch_resume(input);

        [NSNotificationCenter.defaultCenter addObserverForName:nil object:nil queue:nil usingBlock:^(NSNotification *note) {
            if ([note.name hasPrefix:@"kMRMediaRemote"]) dispatch_async(queue, ^{ changed(); });
        }];
        registerFn(queue);
        dispatch_async(queue, ^{ changed(); });
        CFRunLoopAddTimer(CFRunLoopGetCurrent(), CFRunLoopTimerCreateWithHandler(NULL, 0, 3600, 0, 0, ^(CFRunLoopTimerRef t) {}), kCFRunLoopCommonModes);
        CFRunLoopRun();
    }
}
