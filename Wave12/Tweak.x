// Wave12: equalizer for the audio of the apps picked in Settings.
// Covers apps that play through RemoteIO (incl. AVAudioEngine) or AudioQueue.
// AVPlayer streaming and web audio are rendered outside the app and are not touched.
#import <AudioToolbox/AudioToolbox.h>
#import <stdatomic.h>
#import <os/lock.h>
#import "shared.h"
#import "dsp.h"

#define MAX_STREAMS 32
#define CHUNK 512

typedef struct {
    void *owner;                    // AudioUnit or AudioQueueRef
    int active;
    AudioStreamBasicDescription format;
    AudioQueueProcessingTapRef tap;
    W12State dsp;
} Stream;

static Stream streams[MAX_STREAMS];
static os_unfair_lock streamLock = OS_UNFAIR_LOCK_INIT;
static NSHashTable *outputQueues;   // stores raw pointers, guarded by streamLock
static W12Params params[2];
static atomic_uint generation;      // params[generation & 1] is current
static __thread int insideQueueStart;

#pragma mark - Settings

static float num(NSDictionary *d, NSString *key, float fallback) {
    id v = d[key];
    return [v isKindOfClass:[NSNumber class]] ? [v floatValue] : fallback;
}

static void loadParams(void) {
    NSDictionary *d = [NSDictionary dictionaryWithContentsOfFile:W12_PREFS];
    unsigned next = atomic_load(&generation) + 1;
    W12Params *p = &params[next & 1];
    w12_defaults(p);
    p->enabled = num(d, @"enabled", 1) != 0;
    p->limOn = num(d, @"limOn", p->limOn) != 0;
    p->mbcOn = num(d, @"mbcOn", p->mbcOn) != 0;
#define F(name) p->name = num(d, @#name, p->name)
    F(preamp); F(limThresh); F(limRelease); F(limGain); F(xLow); F(xHigh); F(attack); F(release);
#undef F
    for (int i = 0; i < W12_BANDS; i++) p->gain[i] = num(d, [NSString stringWithFormat:@"gain%d", i], 0);
    for (int i = 0; i < 3; i++) {
        p->thresh[i] = num(d, [NSString stringWithFormat:@"thresh%d", i], p->thresh[i]);
        p->ratio[i] = num(d, [NSString stringWithFormat:@"ratio%d", i], p->ratio[i]);
        p->makeup[i] = num(d, [NSString stringWithFormat:@"makeup%d", i], 0);
    }
    atomic_store(&generation, next);
}

static void prefsChanged(CFNotificationCenterRef c, void *o, CFStringRef n, const void *obj, CFDictionaryRef i) {
    loadParams();
}

#pragma mark - Processing (audio thread)

static void processBuffers(Stream *s, AudioBufferList *list, UInt32 frames) {
    const AudioStreamBasicDescription *f = &s->format;
    if (f->mFormatID != kAudioFormatLinearPCM || f->mSampleRate < 8000 || !list || !list->mNumberBuffers) return;
    if (f->mFormatFlags & kAudioFormatFlagIsBigEndian) return;
    BOOL isFloat = (f->mFormatFlags & kAudioFormatFlagIsFloat) && f->mBitsPerChannel == 32;
    BOOL isInt = !(f->mFormatFlags & kAudioFormatFlagIsFloat) && (f->mFormatFlags & kAudioFormatFlagIsSignedInteger);
    BOOL is16 = isInt && f->mBitsPerChannel == 16;
    // 8.24 fixed point, or plain 32-bit integers.
    UInt32 fraction = (f->mFormatFlags & kLinearPCMFormatFlagsSampleFractionMask) >> kLinearPCMFormatFlagsSampleFractionShift;
    BOOL is32 = isInt && (f->mBitsPerChannel == 32 || (f->mBitsPerChannel == 24 && fraction == 24));
    if (!isFloat && !is16 && !is32) return;
    float scale = is16 ? 32768.0f : (fraction ? (float)(1u << fraction) : 2147483648.0f);
    UInt32 width = is16 ? 2 : 4;

    BOOL planar = (f->mFormatFlags & kAudioFormatFlagIsNonInterleaved) != 0;
    UInt32 channels = planar ? list->mNumberBuffers : f->mChannelsPerFrame;
    if (!channels) return;
    UInt32 stride = planar ? 1 : channels;
    uint8_t *base[2] = {NULL, NULL};
    for (UInt32 c = 0; c < MIN(channels, 2u); c++) {
        AudioBuffer *b = &list->mBuffers[planar ? c : 0];
        if (!b->mData) return;
        base[c] = (uint8_t *)b->mData + (planar ? 0 : c * width);
        frames = MIN(frames, b->mDataByteSize / (width * stride));
    }

    unsigned gen = atomic_load(&generation);
    const W12Params *p = &params[gen & 1];
    if (!p->enabled) return;
    if (s->dsp.generation != gen || s->dsp.rate != (float)f->mSampleRate) {
        w12_configure(&s->dsp, p, f->mSampleRate);
        s->dsp.generation = gen;
    }

    float tmp[2][CHUNK];
    for (UInt32 done = 0; done < frames; done += CHUNK) {
        UInt32 n = MIN(frames - done, (UInt32)CHUNK);
        for (int c = 0; c < 2 && base[c]; c++)
            for (UInt32 i = 0; i < n; i++) {
                void *ptr = base[c] + (size_t)(done + i) * stride * width;
                tmp[c][i] = isFloat ? *(float *)ptr : (is16 ? *(int16_t *)ptr : *(int32_t *)ptr) / scale;
            }
        w12_process(&s->dsp, p, tmp[0], base[1] ? tmp[1] : NULL, n);
        for (int c = 0; c < 2 && base[c]; c++)
            for (UInt32 i = 0; i < n; i++) {
                void *ptr = base[c] + (size_t)(done + i) * stride * width;
                if (isFloat) *(float *)ptr = tmp[c][i];
                else if (is16) *(int16_t *)ptr = (int16_t)(tmp[c][i] * 32767.0f);
                else {
                    double v = (double)tmp[c][i] * scale;
                    *(int32_t *)ptr = v >= 2147483647.0 ? INT32_MAX : (int32_t)v;
                }
            }
    }
}

#pragma mark - Stream slots

static Stream *streamFor(void *owner, BOOL create) {
    Stream *found = NULL, *empty = NULL;
    os_unfair_lock_lock(&streamLock);
    for (int i = 0; i < MAX_STREAMS; i++) {
        if (streams[i].owner == owner) { found = &streams[i]; break; }
        if (!streams[i].owner && !empty) empty = &streams[i];
    }
    if (!found && create && empty) {
        memset(empty, 0, sizeof(*empty));
        empty->owner = owner;
        found = empty;
    }
    os_unfair_lock_unlock(&streamLock);
    return found;
}

static void releaseStream(void *owner) {
    Stream *s = streamFor(owner, NO);
    if (!s) return;
    s->active = 0;
    s->owner = NULL;
}

#pragma mark - RemoteIO

static OSStatus renderNotify(void *ref, AudioUnitRenderActionFlags *flags, const AudioTimeStamp *ts,
                             UInt32 bus, UInt32 frames, AudioBufferList *data) {
    Stream *s = ref;
    if (s->active && bus == 0 && (*flags & kAudioUnitRenderAction_PostRender) &&
        !(*flags & kAudioUnitRenderAction_PostRenderError)) {
        processBuffers(s, data, frames);
    }
    return noErr;
}

static void attachUnit(AudioUnit unit) {
    AudioComponentDescription desc = {0};
    if (AudioComponentGetDescription(AudioComponentInstanceGetComponent(unit), &desc) != noErr) return;
    // RemoteIO only: voice processing units are calls and voice chat.
    if (desc.componentType != kAudioUnitType_Output || desc.componentSubType != kAudioUnitSubType_RemoteIO) return;
    AudioStreamBasicDescription format = {0};
    UInt32 size = sizeof(format);
    if (AudioUnitGetProperty(unit, kAudioUnitProperty_StreamFormat, kAudioUnitScope_Input, 0, &format, &size) != noErr) return;
    BOOL isNew = streamFor(unit, NO) == NULL;
    Stream *s = streamFor(unit, YES);
    if (!s) return;
    s->format = format;
    if (isNew && AudioUnitAddRenderNotify(unit, renderNotify, s) != noErr) { releaseStream(unit); return; }
    s->active = 1;
    NSLog(@"[Wave12] RemoteIO %.0f Hz, %u ch", format.mSampleRate, (unsigned)format.mChannelsPerFrame);
}

%hookf(OSStatus, AudioOutputUnitStart, AudioUnit unit) {
    if (unit && !insideQueueStart) attachUnit(unit);
    return %orig;
}

%hookf(OSStatus, AudioComponentInstanceDispose, AudioComponentInstance unit) {
    OSStatus status = %orig;
    releaseStream(unit);
    return status;
}

#pragma mark - AudioQueue

static void tapProcess(void *ref, AudioQueueProcessingTapRef tap, UInt32 frames, AudioTimeStamp *ts,
                       AudioQueueProcessingTapFlags *flags, UInt32 *outFrames, AudioBufferList *data) {
    Stream *s = ref;
    if (AudioQueueProcessingTapGetSourceAudio(tap, frames, ts, flags, outFrames, data) != noErr) return;
    if (s->active) processBuffers(s, data, *outFrames);
}

static void rememberQueue(AudioQueueRef queue) {
    os_unfair_lock_lock(&streamLock);
    NSHashInsert(outputQueues, queue);
    os_unfair_lock_unlock(&streamLock);
}

// Added at first start rather than at creation, so an app's own tap takes priority.
static void attachQueue(AudioQueueRef queue) {
    os_unfair_lock_lock(&streamLock);
    BOOL isOutput = NSHashGet(outputQueues, queue) != NULL;
    os_unfair_lock_unlock(&streamLock);
    if (!isOutput || streamFor(queue, NO)) return;
    Stream *s = streamFor(queue, YES);
    if (!s) return;
    UInt32 maxFrames = 0;
    OSStatus status = AudioQueueProcessingTapNew(queue, tapProcess, s, kAudioQueueProcessingTap_PostEffects,
                                                 &maxFrames, &s->format, &s->tap);
    if (status != noErr) { releaseStream(queue); return; }
    s->active = 1;
    NSLog(@"[Wave12] AudioQueue %.0f Hz", s->format.mSampleRate);
}

%hookf(OSStatus, AudioQueueNewOutput, const AudioStreamBasicDescription *format, AudioQueueOutputCallback callback,
       void *userData, CFRunLoopRef runLoop, CFStringRef mode, UInt32 flags, AudioQueueRef *queue) {
    OSStatus status = %orig;
    if (status == noErr && queue) rememberQueue(*queue);
    return status;
}

%hookf(OSStatus, AudioQueueNewOutputWithDispatchQueue, AudioQueueRef *queue, const AudioStreamBasicDescription *format,
       UInt32 flags, dispatch_queue_t callbackQueue, AudioQueueOutputCallbackBlock block) {
    OSStatus status = %orig;
    if (status == noErr && queue) rememberQueue(*queue);
    return status;
}

%hookf(OSStatus, AudioQueueStart, AudioQueueRef queue, const AudioTimeStamp *start) {
    attachQueue(queue);
    insideQueueStart++;
    OSStatus status = %orig;
    insideQueueStart--;
    return status;
}

%hookf(OSStatus, AudioQueueDispose, AudioQueueRef queue, Boolean immediate) {
    os_unfair_lock_lock(&streamLock);
    NSHashRemove(outputQueues, queue);
    os_unfair_lock_unlock(&streamLock);
    Stream *s = streamFor(queue, NO);
    if (s) s->active = 0;
    OSStatus status = %orig;
    releaseStream(queue);
    return status;
}

%ctor {
    @autoreleasepool {
        NSString *bundle = NSBundle.mainBundle.bundleIdentifier;
        NSArray *apps = [NSDictionary dictionaryWithContentsOfFile:W12_PREFS][@"apps"];
        if (!bundle || ![apps containsObject:bundle]) return;
        outputQueues = [[NSHashTable alloc] initWithOptions:NSPointerFunctionsOpaqueMemory | NSPointerFunctionsOpaquePersonality capacity:8];
        loadParams();
        CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(), NULL, prefsChanged,
            CFSTR(W12_NOTE), NULL, CFNotificationSuspensionBehaviorDeliverImmediately);
        %init;
        NSLog(@"[Wave12] active in %@", bundle);
    }
}
