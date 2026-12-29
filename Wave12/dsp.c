#include <math.h>
#include <string.h>
#include "dsp.h"

#define PI_F 3.14159265358979f

static float db2lin(float db) { return powf(10.0f, db / 20.0f); }
static float clampf(float v, float lo, float hi) { return v < lo ? lo : (v > hi ? hi : v); }
static float timecoef(float ms, float rate) { return expf(-1.0f / (clampf(ms, 0.1f, 5000.0f) * 0.001f * rate)); }

static const W12Coef kBypass = {1, 0, 0, 0, 0};

static W12Coef norm(float b0, float b1, float b2, float a0, float a1, float a2) {
    W12Coef c = {b0 / a0, b1 / a0, b2 / a0, a1 / a0, a2 / a0};
    return c;
}

// RBJ Audio EQ Cookbook. type: 0 peak, 1 low-pass, 2 high-pass, 3 all-pass.
static W12Coef design(int type, float freq, float q, float gainDb, float rate) {
    freq = clampf(freq, 10.0f, rate * 0.45f);
    float w = 2 * PI_F * freq / rate, cs = cosf(w), al = sinf(w) / (2 * q);
    if (type == 0) {
        float A = powf(10.0f, gainDb / 40.0f);
        return norm(1 + al * A, -2 * cs, 1 - al * A, 1 + al / A, -2 * cs, 1 - al / A);
    }
    if (type == 1) return norm((1 - cs) / 2, 1 - cs, (1 - cs) / 2, 1 + al, -2 * cs, 1 - al);
    if (type == 2) return norm((1 + cs) / 2, -(1 + cs), (1 + cs) / 2, 1 + al, -2 * cs, 1 - al);
    return norm(1 - al, -2 * cs, 1 + al, 1 + al, -2 * cs, 1 - al);
}

static inline float run(const W12Coef *c, W12Z *z, float x) {
    float y = c->b0 * x + z->z1;
    z->z1 = c->b1 * x - c->a1 * y + z->z2;
    z->z2 = c->b2 * x - c->a2 * y;
    if (fabsf(z->z1) < 1e-20f) z->z1 = 0;       // avoid denormals
    if (fabsf(z->z2) < 1e-20f) z->z2 = 0;
    return y;
}

void w12_defaults(W12Params *p) {
    memset(p, 0, sizeof(*p));
    p->enabled = 1; p->limOn = 1; p->mbcOn = 0;
    p->limThresh = -1; p->limRelease = 120;
    p->xLow = 250; p->xHigh = 4000; p->attack = 15; p->release = 200;
    for (int i = 0; i < 3; i++) { p->thresh[i] = -18; p->ratio[i] = 2; }
}

void w12_configure(W12State *s, const W12Params *p, float rate) {
    s->rate = rate;
    for (int i = 0; i < W12_BANDS; i++) {
        float g = clampf(p->gain[i], -12, 12);
        // Bands too close to Nyquist, and flat bands, are skipped.
        s->eq[i] = (W12Freqs[i] >= rate * 0.45f || fabsf(g) < 0.05f) ? kBypass : design(0, W12Freqs[i], 1.41f, g, rate);
    }
    float lo = clampf(p->xLow, 60, 1200), hi = clampf(p->xHigh, 1500, 8000);
    const float q = 0.70710678f;                // two of these in series = Linkwitz-Riley 4th order
    s->lpL = design(1, lo, q, 0, rate); s->hpL = design(2, lo, q, 0, rate);
    s->lpH = design(1, hi, q, 0, rate); s->hpH = design(2, hi, q, 0, rate);
    s->apH = design(3, hi, q, 0, rate);         // keeps the low band in phase with the other two
    s->preamp = db2lin(clampf(p->preamp, -12, 12));
    s->limThresh = db2lin(clampf(p->limThresh, -30, 0));
    s->limGain = db2lin(clampf(p->limGain, 0, 10));
    s->limRel = timecoef(p->limRelease, rate);
    s->atk = timecoef(p->attack, rate);
    s->rel = timecoef(p->release, rate);
}

void w12_process(W12State *s, const W12Params *p, float *left, float *right, int frames) {
    if (!p->enabled) return;
    int channels = right ? 2 : 1;
    float *data[2] = {left, right};
    for (int n = 0; n < frames; n++) {
        float x[2] = {0, 0};
        for (int c = 0; c < channels; c++) {
            float v = data[c][n] * s->preamp;
            if (!isfinite(v)) v = 0;
            for (int i = 0; i < W12_BANDS; i++) v = run(&s->eq[i], &s->zeq[c][i], v);
            x[c] = v;
        }
        if (p->mbcOn) {
            float band[2][3] = {{0}};
            for (int c = 0; c < channels; c++) {
                float low = run(&s->lpL, &s->zlpL[c][1], run(&s->lpL, &s->zlpL[c][0], x[c]));
                float rest = run(&s->hpL, &s->zhpL[c][1], run(&s->hpL, &s->zhpL[c][0], x[c]));
                band[c][0] = run(&s->apH, &s->zap[c], low);
                band[c][1] = run(&s->lpH, &s->zlpH[c][1], run(&s->lpH, &s->zlpH[c][0], rest));
                band[c][2] = run(&s->hpH, &s->zhpH[c][1], run(&s->hpH, &s->zhpH[c][0], rest));
                x[c] = 0;
            }
            for (int b = 0; b < 3; b++) {
                float peak = fmaxf(fabsf(band[0][b]), fabsf(band[1][b]));   // stereo linked
                float k = peak > s->env[b] ? s->atk : s->rel;
                s->env[b] = k * s->env[b] + (1 - k) * peak;
                float over = 20 * log10f(s->env[b] + 1e-9f) - p->thresh[b];
                float gainDb = p->makeup[b];
                if (over > 0) gainDb += over * (1.0f / clampf(p->ratio[b], 1, 20) - 1);
                float g = db2lin(gainDb);
                for (int c = 0; c < channels; c++) x[c] += band[c][b] * g;
            }
        }
        if (p->limOn) {
            x[0] *= s->limGain; x[1] *= s->limGain;
            float peak = fmaxf(fabsf(x[0]), fabsf(x[1]));
            s->limEnv = peak > s->limEnv ? peak : s->limRel * s->limEnv + (1 - s->limRel) * peak;
            if (s->limEnv > s->limThresh) {
                float g = s->limThresh / s->limEnv;
                x[0] *= g; x[1] *= g;
            }
        }
        for (int c = 0; c < channels; c++) data[c][n] = clampf(x[c], -1, 1);
    }
}
