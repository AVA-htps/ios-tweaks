// Wave12 DSP: 12-band EQ, 3-band compressor, limiter. Plain C, no iOS dependencies.
#ifndef W12_DSP_H
#define W12_DSP_H
#define W12_BANDS 12

static const float W12Freqs[W12_BANDS] = {20, 31, 62, 125, 250, 500, 1000, 2000, 4000, 8000, 12000, 16000};

typedef struct {
    int enabled, limOn, mbcOn;
    float preamp, gain[W12_BANDS];              // dB
    float limThresh, limRelease, limGain;       // dB, ms, dB
    float xLow, xHigh, attack, release;         // Hz, Hz, ms, ms
    float thresh[3], ratio[3], makeup[3];       // dB, n:1, dB
} W12Params;

typedef struct { float b0, b1, b2, a1, a2; } W12Coef;
typedef struct { float z1, z2; } W12Z;

typedef struct {
    float rate;
    unsigned generation;                        // 0 = coefficients not computed yet
    W12Coef eq[W12_BANDS], lpL, hpL, lpH, hpH, apH;
    float preamp, limThresh, limGain, limRel, atk, rel;
    W12Z zeq[2][W12_BANDS], zlpL[2][2], zhpL[2][2], zlpH[2][2], zhpH[2][2], zap[2];
    float env[3], limEnv;
} W12State;

void w12_defaults(W12Params *p);
void w12_configure(W12State *s, const W12Params *p, float rate);
// Processes in place. right may be NULL for mono.
void w12_process(W12State *s, const W12Params *p, float *left, float *right, int frames);
#endif
