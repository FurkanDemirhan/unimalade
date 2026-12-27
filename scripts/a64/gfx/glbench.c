/* GLES 2 on a pbuffer through the system's libEGL: proves the driver (GL_RENDERER, a checked pixel) and times one scene
 * (640x480, 8 blended textured full screen layers per frame; then small draws). usage: glbench [frames]
 * Build: scripts/a64/gfx/run.sh glbench.sh -> artifacts/scratch/a64/gfx/out/glbench */
#include <EGL/egl.h>
#include <GLES2/gl2.h>
#include <stdio.h>
#include <stdlib.h>
#include <sys/resource.h>
#include <time.h>

#define CHECK(x) do { if (!(x)) { printf("FAIL line %d: %s (egl 0x%x, gl 0x%x)\n", __LINE__, #x, eglGetError(), glGetError()); exit(1); } } while (0)
static double now(void) { struct timespec t; clock_gettime(CLOCK_MONOTONIC, &t); return t.tv_sec + t.tv_nsec * 1e-9; }
static double cpu(void) { struct rusage u; getrusage(RUSAGE_SELF, &u);
    return u.ru_utime.tv_sec + u.ru_stime.tv_sec + 1e-6 * (u.ru_utime.tv_usec + u.ru_stime.tv_usec); }
static GLuint shader(GLenum type, const char *src) {
    GLint ok; GLuint s = glCreateShader(type);
    glShaderSource(s, 1, &src, 0); glCompileShader(s); glGetShaderiv(s, GL_COMPILE_STATUS, &ok); CHECK(ok);
    return s;
}

int main(int argc, char **argv) {
    int frames = argc > 1 ? atoi(argv[1]) : 100, w = 640, h = 480;
    static const EGLint ca[] = { EGL_SURFACE_TYPE, EGL_PBUFFER_BIT, EGL_RENDERABLE_TYPE, EGL_OPENGL_ES2_BIT,
                                 EGL_RED_SIZE, 8, EGL_GREEN_SIZE, 8, EGL_BLUE_SIZE, 8, EGL_NONE };
    static const EGLint xa[] = { EGL_CONTEXT_CLIENT_VERSION, 2, EGL_NONE };
    const EGLint pa[] = { EGL_WIDTH, w, EGL_HEIGHT, h, EGL_NONE };
    double t0 = now();
    EGLDisplay d = eglGetDisplay(EGL_DEFAULT_DISPLAY); EGLConfig c; EGLint n;
    CHECK(eglInitialize(d, 0, 0));
    CHECK(eglChooseConfig(d, ca, &c, 1, &n) && n);
    EGLSurface s = eglCreatePbufferSurface(d, c, pa); CHECK(s != EGL_NO_SURFACE);
    EGLContext x = eglCreateContext(d, c, EGL_NO_CONTEXT, xa); CHECK(x != EGL_NO_CONTEXT);
    CHECK(eglMakeCurrent(d, s, s, x));
    printf("GL_RENDERER %s\nGL_VERSION %s\n", glGetString(GL_RENDERER), glGetString(GL_VERSION));

    GLuint p = glCreateProgram();
    glAttachShader(p, shader(GL_VERTEX_SHADER, "attribute vec2 a; uniform vec4 r; varying vec2 t;"
        "void main() { t = a; gl_Position = vec4(r.xy + a * r.zw, 0.0, 1.0); }"));
    glAttachShader(p, shader(GL_FRAGMENT_SHADER, "precision mediump float; uniform sampler2D s; uniform float al; varying vec2 t;"
        "void main() { gl_FragColor = vec4(texture2D(s, t).rgb, al); }"));
    glBindAttribLocation(p, 0, "a"); glLinkProgram(p); glUseProgram(p);
    static unsigned char tex[256 * 256 * 4];
    for (int i = 0; i < 256 * 256 * 4; i++) tex[i] = (i % 4 == 2) ? 200 : (i / 1024) & 255;
    GLuint tn; glGenTextures(1, &tn); glBindTexture(GL_TEXTURE_2D, tn);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, GL_LINEAR); glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, GL_LINEAR);
    glTexImage2D(GL_TEXTURE_2D, 0, GL_RGBA, 256, 256, 0, GL_RGBA, GL_UNSIGNED_BYTE, tex);
    static const float q[] = { 0, 0, 1, 0, 0, 1, 1, 1 };
    glVertexAttribPointer(0, 2, GL_FLOAT, GL_FALSE, 0, q); glEnableVertexAttribArray(0);
    GLint r = glGetUniformLocation(p, "r"), al = glGetUniformLocation(p, "al");
    glViewport(0, 0, w, h); glEnable(GL_BLEND); glBlendFunc(GL_SRC_ALPHA, GL_ONE_MINUS_SRC_ALPHA);
    unsigned char px[4];

    for (int round = 0; round < 2; round++) {          /* round 0: one warm up frame (shader JIT), round 1: timed */
        int nf = round ? frames : 1; double a = now(), b = cpu();
        for (int f = 0; f < nf; f++) {
            glClearColor(0, 0, 0, 1); glClear(GL_COLOR_BUFFER_BIT);
            glUniform4f(r, -1, -1, 2, 2); glUniform1f(al, 0.3f);
            for (int l = 0; l < 8; l++) glDrawArrays(GL_TRIANGLE_STRIP, 0, 4);
            glReadPixels(w / 2, h / 2, 1, 1, GL_RGBA, GL_UNSIGNED_BYTE, px);     /* finishes the frame */
        }
        if (!round) printf("first frame after %.0f ms from eglGetDisplay\n", (now() - t0) * 1000);
        else printf("layers: %.1f fps, %.1f ms CPU/frame, centre pixel %d,%d,%d,%d\n", nf / (now() - a), (cpu() - b) * 1000 / nf, px[0], px[1], px[2], px[3]);
    }
    CHECK(glGetError() == GL_NO_ERROR && px[2] > 100);
    double a = now(), b = cpu(); int draws = 20000;
    glUniform4f(r, -0.5f, -0.5f, 0.05f, 0.05f);
    for (int i = 0; i < draws; i++) glDrawArrays(GL_TRIANGLE_STRIP, 0, 4);
    glFinish();
    printf("small draws: %.0f /s, %.2f s CPU\n", draws / (now() - a), cpu() - b);
    char line[256]; FILE *m = fopen("/proc/self/status", "r");
    while (m && fgets(line, sizeof line, m)) if (line[0] == 'V' && line[1] == 'm' && (line[2] == 'R' || line[2] == 'H')) printf("%s", line);
    printf("PASS\n");
    return 0;
}
