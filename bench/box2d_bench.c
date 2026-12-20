// Box2D v3 side of the benchmark. Same scenes as `plumb bench`, but not the same work per step:
// Box2D runs 4 soft-step substeps with warm starting, relaxation and continuous collision.
// Set PLUMB_BENCH_NO_CCD=1 to turn continuous collision off for a closer comparison.
// Sleeping is off unless PLUMB_BENCH_SLEEP=1 is set (`plumb bench` is the same: off unless asked).
// 1. Rotating Box Pyramid Stacking (210 & 820 OBBs with Coulomb friction)
// 2. Mixed Rotating OBB + Circle Cascade (5,000 & 10,000 dynamic rigid bodies)
#include "box2d/box2d.h"
#include <stdio.h>
#include <stdlib.h>
#include <stdint.h>
#include <time.h>

static uint64_t lcg_next(uint64_t *s) {
    *s = (*s) * 6364136223846793005ULL + 1442695040888963407ULL;
    return *s;
}

static double now_sec(void) {
    struct timespec ts;
    clock_gettime(CLOCK_MONOTONIC, &ts);
    return (double)ts.tv_sec + (double)ts.tv_nsec * 1e-9;
}

static b2WorldId make_walled_world(float gravity_y) {
    b2WorldDef wdef = b2DefaultWorldDef();
    wdef.gravity = (b2Vec2){ 0.0f, gravity_y };
    wdef.enableSleep = getenv("PLUMB_BENCH_SLEEP") != NULL;
    if (getenv("PLUMB_BENCH_NO_CCD") != NULL) {
        wdef.enableContinuous = false;
    }
    b2WorldId world = b2CreateWorld(&wdef);

    b2BodyDef groundDef = b2DefaultBodyDef();
    b2BodyId ground = b2CreateBody(world, &groundDef);
    b2ShapeDef wallShape = b2DefaultShapeDef();
    wallShape.material.restitution = 0.25f;
    wallShape.material.friction = 0.5f;

    b2Segment walls[4] = {
        { {0.0f, 0.0f}, {1000.0f, 0.0f} },
        { {0.0f, 1000.0f}, {1000.0f, 1000.0f} },
        { {0.0f, 0.0f}, {0.0f, 1000.0f} },
        { {1000.0f, 0.0f}, {1000.0f, 1000.0f} },
    };
    for (int i = 0; i < 4; ++i) {
        b2CreateSegmentShape(ground, &wallShape, &walls[i]);
    }
    return world;
}

static void run_pyramid(const char *label, int rows, int steps, int with_ball) {
    b2WorldId world = make_walled_world(-98.0f);
    b2ShapeDef boxShape = b2DefaultShapeDef();
    boxShape.density = 1.0f;
    boxShape.material.restitution = 0.1f;
    boxShape.material.friction = 0.5f;

    float hx = 8.0f, hy = 8.0f;
    b2Polygon poly = b2MakeBox(hx, hy);

    int count = 0;
    for (int r = 0; r < rows; ++r) {
        int cols = rows - r;
        float y = hy + (float)r * (hy * 2.02f);
        float start_x = 500.0f - (float)(cols - 1) * (hx * 1.05f);
        for (int c = 0; c < cols; ++c) {
            b2BodyDef bd = b2DefaultBodyDef();
            bd.type = b2_dynamicBody;
            bd.position = (b2Vec2){ start_x + (float)c * (hx * 2.10f), y };
            b2BodyId body = b2CreateBody(world, &bd);
            b2CreatePolygonShape(body, &boxShape, &poly);
            count++;
        }
    }

    // Wrecking ball hitting pyramid from left (left out for the resting `stack_*` scenes)
    if (with_ball) {
        b2BodyDef wbd = b2DefaultBodyDef();
        wbd.type = b2_dynamicBody;
        wbd.position = (b2Vec2){ 80.0f, 120.0f };
        wbd.linearVelocity = (b2Vec2){ 260.0f, 40.0f };
        b2BodyId ball = b2CreateBody(world, &wbd);
        b2ShapeDef ballShape = b2DefaultShapeDef();
        ballShape.density = 4.0f;
        ballShape.material.restitution = 0.4f;
        ballShape.material.friction = 0.3f;
        b2Circle c = { {0.0f, 0.0f}, 22.0f };
        b2CreateCircleShape(ball, &ballShape, &c);
        count++;
    }

    const float dt = 1.0f / 64.0f;
    double t0 = now_sec();
    for (int s = 0; s < steps; ++s) {
        b2World_Step(world, dt, 4);
    }
    double elapsed = now_sec() - t0;
    printf("box2d_v3 | %-14s | N=%5d | steps=%4d | total=%.3fs | %7.1f us/step | %5.2fM body-steps/s | awake=%d\n",
           label, count, steps, elapsed, (elapsed * 1e6) / steps, ((double)count * steps) / (elapsed * 1e6),
           b2World_GetAwakeBodyCount(world));
    b2DestroyWorld(world);
}

static void run_mixed_cascade(const char *label, int n, int steps) {
    b2WorldId world = make_walled_world(-98.0f);

    b2ShapeDef boxShape = b2DefaultShapeDef();
    boxShape.density = 1.0f;
    boxShape.material.restitution = 0.35f;
    boxShape.material.friction = 0.4f;
    b2Polygon poly = b2MakeBox(3.5f, 3.5f);

    b2ShapeDef circleShape = b2DefaultShapeDef();
    circleShape.density = 1.0f;
    circleShape.material.restitution = 0.55f;
    circleShape.material.friction = 0.3f;
    b2Circle circle = { {0.0f, 0.0f}, 3.5f };

    uint64_t seed = 0xDEADBEEF12345678ULL;
    for (int i = 0; i < n; ++i) {
        int cols = 100;
        float x = 30.0f + (float)(i % cols) * 9.4f;
        float y = 200.0f + (float)(i / cols) * 7.8f;
        if (y > 970.0f) y = 970.0f - (float)(i % 60) * 5.0f;
        float vx = (float)((int64_t)(lcg_next(&seed) >> 33) % 100 - 50);
        float vy = (float)((int64_t)(lcg_next(&seed) >> 33) % 40 - 20);

        b2BodyDef bd = b2DefaultBodyDef();
        bd.type = b2_dynamicBody;
        bd.position = (b2Vec2){ x, y };
        bd.linearVelocity = (b2Vec2){ vx, vy };
        bd.rotation = b2MakeRot((float)(i % 360) * 0.01745329f);
        b2BodyId body = b2CreateBody(world, &bd);
        if ((i & 1) == 0) {
            b2CreatePolygonShape(body, &boxShape, &poly);
        } else {
            b2CreateCircleShape(body, &circleShape, &circle);
        }
    }

    const float dt = 1.0f / 64.0f;
    double t0 = now_sec();
    for (int s = 0; s < steps; ++s) {
        b2World_Step(world, dt, 4);
    }
    double elapsed = now_sec() - t0;
    printf("box2d_v3 | %-14s | N=%5d | steps=%4d | total=%.3fs | %7.1f us/step | %5.2fM body-steps/s\n",
           label, n, steps, elapsed, (elapsed * 1e6) / steps, ((double)n * steps) / (elapsed * 1e6));
    b2DestroyWorld(world);
}

int main(void) {
    printf("box2d_v3 config: substeps=4, warm starting on, continuous=%s, sleep %s, 1 thread\n",
           getenv("PLUMB_BENCH_NO_CCD") != NULL ? "off" : "on",
           getenv("PLUMB_BENCH_SLEEP") != NULL ? "on" : "off");
    run_pyramid("pyramid_210", 20, 300, 1);
    run_pyramid("pyramid_820", 40, 300, 1);
    run_mixed_cascade("mixed_5000", 5000, 300);
    run_mixed_cascade("mixed_10000", 10000, 300);
    // The same pyramids left alone (no wrecking ball), for twice as long.
    run_pyramid("stack_210", 20, 600, 0);
    run_pyramid("stack_820", 40, 600, 0);
    return 0;
}
