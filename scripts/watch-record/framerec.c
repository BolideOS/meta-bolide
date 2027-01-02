/* framerec: films the watch screen from inside the compositor.
 *
 * Preloaded into bolide-shell by record.sh, for development only; never part
 * of an image. While the file /tmp/framerec/on exists, every finished frame is
 * copied just before it is shown and written to /tmp/framerec/clip.raw with
 * the time it was shown. Apps are in the picture: the shell draws them.
 *
 * File: per frame a header (u32 magic, u32 width, u32 height, u32 words,
 * u64 microseconds) and "words" u32 of data: the frame XOR the one before,
 * as runs. A run starts with n (n unchanged pixels) or 1<<31|n (n pixels
 * follow). Rows go bottom to top, pixels are RGBA.
 *
 * Waiting for the GPU would slow down what is being filmed, so a frame is
 * fetched LATE frames after it was drawn. The last ones of a clip are lost. */
#define _GNU_SOURCE
#include <EGL/egl.h>
#include <GLES3/gl3.h>
#include <dlfcn.h>
#include <pthread.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <unistd.h>

#define DIR "/tmp/framerec/"
#define SLOTS 48
#define LATE 2
#define BUFFERS (LATE + 1)

struct header { uint32_t magic, w, h, words; uint64_t us; };
struct slot { struct header head; uint32_t *px; };

static struct slot slots[SLOTS];
static unsigned put, got;  /* slots written and read so far */
static int recording, closing, dropped;
static GLuint buffers[BUFFERS];
static struct header heads[BUFFERS];
static unsigned drawn;
static uint64_t readback;
static pthread_mutex_t lock = PTHREAD_MUTEX_INITIALIZER;
static pthread_cond_t wake = PTHREAD_COND_INITIALIZER;

static uint64_t now(void)
{
    struct timespec t;
    clock_gettime(CLOCK_MONOTONIC, &t);
    return t.tv_sec * 1000000ull + t.tv_nsec / 1000;
}

static uint32_t encode(const uint32_t *cur, uint32_t *old, uint32_t n,
                       uint32_t *out)
{
    uint32_t i = 0, o = 0;
    while (i < n) {
        uint32_t from = i;
        while (i < n && cur[i] == old[i])
            ++i;
        if (i > from)
            out[o++] = i - from;
        from = i;
        while (i < n && cur[i] != old[i])
            ++i;
        if (i > from) {
            out[o++] = 1u << 31 | (i - from);
            for (; from < i; ++from)
                out[o++] = cur[from] ^ old[from];
        }
    }
    memcpy(old, cur, n * 4);
    return o;
}

static void *writer(void *unused)
{
    FILE *file = fopen(DIR "clip.raw", "wb");
    uint32_t *old = NULL, *out = NULL, size = 0;
    (void)unused;
    for (;;) {
        pthread_mutex_lock(&lock);
        while (got == put && !closing)
            pthread_cond_wait(&wake, &lock);
        const int end = got == put;
        pthread_mutex_unlock(&lock);
        if (end)
            break;
        struct slot *s = &slots[got % SLOTS];
        const uint32_t n = s->head.w * s->head.h;
        if (n != size) {
            free(old);
            free(out);
            old = calloc(n, 4);
            out = malloc(n * 8 + 8);
            size = n;
        }
        s->head.words = encode(s->px, old, n, out);
        if (file) {
            fwrite(&s->head, sizeof s->head, 1, file);
            fwrite(out, 4, s->head.words, file);
        }
        pthread_mutex_lock(&lock);
        ++got;
        pthread_mutex_unlock(&lock);
    }
    if (file)
        fclose(file);
    free(old);
    free(out);
    file = fopen(DIR "done", "w");
    if (file) {
        fprintf(file, "frames %u dropped %d readback %.1f ms\n", put, dropped,
                put ? readback / 1000.0 / put : 0.0);
        fclose(file);
    }
    pthread_mutex_lock(&lock);
    recording = 0;
    pthread_mutex_unlock(&lock);
    return NULL;
}

static void *(*mapBuffer)(GLenum, GLintptr, GLsizeiptr, GLbitfield);
static GLboolean (*unmapBuffer)(GLenum);

/* Hands the frame in the bound buffer to the writer. */
static void store(const struct header *head)
{
    const uint32_t bytes = head->w * head->h * 4;
    pthread_mutex_lock(&lock);
    const int full = put - got >= SLOTS;
    pthread_mutex_unlock(&lock);
    const void *px = full ? NULL
        : mapBuffer(GL_PIXEL_PACK_BUFFER, 0, bytes, GL_MAP_READ_BIT);
    if (!px) {
        ++dropped;
        return;
    }
    struct slot *s = &slots[put % SLOTS];
    if (!s->px)
        s->px = malloc(bytes);
    s->head = *head;
    memcpy(s->px, px, bytes);
    unmapBuffer(GL_PIXEL_PACK_BUFFER);
    pthread_mutex_lock(&lock);
    ++put;
    pthread_cond_signal(&wake);
    pthread_mutex_unlock(&lock);
}

static void capture(EGLDisplay display, EGLSurface surface)
{
    EGLint w = 0, h = 0;
    GLint fbo = 0, align = 4, bound = 0;
    const uint64_t start = now();
    eglQuerySurface(display, surface, EGL_WIDTH, &w);
    eglQuerySurface(display, surface, EGL_HEIGHT, &h);
    if (w <= 0 || h <= 0)
        return;
    glGetIntegerv(GL_FRAMEBUFFER_BINDING, &fbo);
    glGetIntegerv(GL_PACK_ALIGNMENT, &align);
    glGetIntegerv(GL_PIXEL_PACK_BUFFER_BINDING, &bound);
    if (!buffers[0]) {
        mapBuffer = (void *)eglGetProcAddress("glMapBufferRange");
        unmapBuffer = (void *)eglGetProcAddress("glUnmapBuffer");
        glGenBuffers(BUFFERS, buffers);
        for (int i = 0; i < BUFFERS; ++i) {
            glBindBuffer(GL_PIXEL_PACK_BUFFER, buffers[i]);
            glBufferData(GL_PIXEL_PACK_BUFFER, w * h * 4, NULL, GL_STREAM_READ);
        }
    }
    if (drawn >= LATE) {
        const unsigned i = (drawn - LATE) % BUFFERS;
        glBindBuffer(GL_PIXEL_PACK_BUFFER, buffers[i]);
        store(&heads[i]);
    }
    const unsigned i = drawn++ % BUFFERS;
    heads[i] = (struct header){0x46524d45, w, h, 0, start};
    glBindBuffer(GL_PIXEL_PACK_BUFFER, buffers[i]);
    glBindFramebuffer(GL_FRAMEBUFFER, 0);
    glPixelStorei(GL_PACK_ALIGNMENT, 4);
    glReadPixels(0, 0, w, h, GL_RGBA, GL_UNSIGNED_BYTE, NULL);
    glPixelStorei(GL_PACK_ALIGNMENT, align);
    glBindFramebuffer(GL_FRAMEBUFFER, fbo);
    glBindBuffer(GL_PIXEL_PACK_BUFFER, bound);
    readback += now() - start;
}

/* Also runs when nothing is drawn any more, so a clip always gets closed. */
static void *watcher(void *unused)
{
    (void)unused;
    for (;;) {
        usleep(100000);
        const int on = access(DIR "on", F_OK) == 0;
        pthread_mutex_lock(&lock);
        if (on && !recording) {
            pthread_t thread;
            put = got = drawn = 0;
            closing = dropped = 0;
            readback = 0;
            recording = pthread_create(&thread, NULL, writer, NULL) == 0;
            if (recording)
                pthread_detach(thread);
        } else if (!on && recording) {
            closing = 1;
            pthread_cond_signal(&wake);
        }
        pthread_mutex_unlock(&lock);
    }
    return NULL;
}

EGLBoolean eglSwapBuffers(EGLDisplay display, EGLSurface surface)
{
    static EGLBoolean (*real)(EGLDisplay, EGLSurface);
    if (!real) {
        pthread_t thread;
        real = (EGLBoolean (*)(EGLDisplay, EGLSurface))
            dlsym(RTLD_NEXT, "eglSwapBuffers");
        if (pthread_create(&thread, NULL, watcher, NULL) == 0)
            pthread_detach(thread);
    }
    pthread_mutex_lock(&lock);
    const int film = recording && !closing;
    pthread_mutex_unlock(&lock);
    if (film)
        capture(display, surface);
    return real(display, surface);
}
