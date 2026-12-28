/* Off-screen proof that a GLES library draws: load it, a pbuffer of the J7's size, clear + a full-screen shaded triangle.
 * usage: glprobe libGLES_mali.so */
extern int printf(const char *, ...);
extern void *dlopen(const char *, int), *dlsym(void *, const char *);
extern const char *dlerror(void);
struct timespec { long s, ns; };
extern int clock_gettime(int, struct timespec *);
extern int fflush(void *), fclose(void *);
extern void *fopen(const char *, const char *);
extern char *fgets(char *, int, void *), *getenv(const char *), *strstr(const char *, const char *);
static void step(const char *s) { printf("step %s\n", s); fflush(0); }
static void *lib;
#define F(ret, name, ...) ret (*name)(__VA_ARGS__) = (ret (*)(__VA_ARGS__))dlsym(lib, #name); if (!name) { printf("no %s\n", #name); return 1; }
static long long now(void) { struct timespec t; clock_gettime(1, &t); return t.s * 1000000000LL + t.ns; }
int main(int argc, char **argv) {
    enum { W = 720, H = 1280, N = 100 };
    lib = dlopen(argv[1], 2);
    if (!lib) { printf("dlopen: %s\n", dlerror()); return 1; }
    step("loaded");
    if (getenv("MAPS")) { void *m = fopen("/proc/self/maps", "r"); char l[256]; while (m && fgets(l, sizeof l, m)) if (strstr(l, "r-xp")) printf("%s", l); if (m) fclose(m); fflush(0); }
    F(void *, eglGetDisplay, void *) F(int, eglInitialize, void *, int *, int *) F(int, eglGetError, void)
    F(int, eglChooseConfig, void *, const int *, void **, int, int *)
    F(void *, eglCreatePbufferSurface, void *, void *, const int *) F(void *, eglCreateContext, void *, void *, void *, const int *)
    F(int, eglMakeCurrent, void *, void *, void *, void *) F(const char *, glGetString, unsigned)
    F(unsigned, glCreateShader, unsigned) F(void, glShaderSource, unsigned, int, const char **, const int *)
    F(void, glCompileShader, unsigned) F(unsigned, glCreateProgram, void) F(void, glAttachShader, unsigned, unsigned)
    F(void, glBindAttribLocation, unsigned, unsigned, const char *) F(void, glLinkProgram, unsigned)
    F(void, glGetProgramiv, unsigned, unsigned, int *) F(void, glUseProgram, unsigned)
    F(void, glVertexAttribPointer, unsigned, int, unsigned, unsigned char, int, const void *)
    F(void, glEnableVertexAttribArray, unsigned) F(void, glViewport, int, int, int, int)
    F(void, glClearColor, float, float, float, float) F(void, glClear, unsigned) F(void, glDrawArrays, unsigned, int, int)
    F(void, glFinish, void) F(void, glReadPixels, int, int, int, int, unsigned, unsigned, void *)
    step("get display"); void *d = eglGetDisplay(0); int maj = 0, min = 0, n = 0; step("initialize");
    if (!eglInitialize(d, &maj, &min)) { printf("eglInitialize failed %x\n", eglGetError()); return 1; }
    step("config"); const int ca[] = {0x3033 /* SURFACE_TYPE */, 1 /* PBUFFER */, 0x3040, 4 /* ES2 */, 0x3024, 8, 0x3023, 8, 0x3022, 8, 0x3038};
    void *cfg;
    if (!eglChooseConfig(d, ca, &cfg, 1, &n) || !n) { printf("no config %x\n", eglGetError()); return 1; }
    step("surface"); const int pa[] = {0x3057, W, 0x3056, H, 0x3038}, xa[] = {0x3098, 2, 0x3038};
    void *s = eglCreatePbufferSurface(d, cfg, pa), *c = eglCreateContext(d, cfg, 0, xa);
    if (!s || !c || !eglMakeCurrent(d, s, s, c)) { printf("no context %x\n", eglGetError()); return 1; }
    step("current"); printf("EGL %d.%d\nGL_RENDERER %s\nGL_VERSION %s\n", maj, min, glGetString(0x1F01), glGetString(0x1F02));
    const char *vs = "attribute vec2 p;varying vec2 v;void main(){v=p;gl_Position=vec4(p,0.0,1.0);}";
    const char *fs = "precision mediump float;varying vec2 v;void main(){float a=0.0;for(int i=0;i<8;i++)a+=sin(v.x*float(i)+v.y);gl_FragColor=vec4(0.0,1.0,a*0.0,1.0);}";
    fflush(0); unsigned v = glCreateShader(0x8B31), f = glCreateShader(0x8B30), p = glCreateProgram();
    glShaderSource(v, 1, &vs, 0); glCompileShader(v); glShaderSource(f, 1, &fs, 0); glCompileShader(f);
    glAttachShader(p, v); glAttachShader(p, f); glBindAttribLocation(p, 0, "p"); glLinkProgram(p);
    int ok = 0; glGetProgramiv(p, 0x8B82, &ok);
    static const float tri[] = {-1, -1, 3, -1, -1, 3};
    glUseProgram(p); glVertexAttribPointer(0, 2, 0x1406, 0, 0, tri); glEnableVertexAttribArray(0); glViewport(0, 0, W, H);
    unsigned char px[4] = {0};
    long long t = now();
    for (int i = 0; i < N; i++) { glClearColor(1, 0, 0, 1); glClear(0x4000); glDrawArrays(4, 0, 3); glFinish(); }
    t = now() - t;
    glReadPixels(W / 2, H / 2, 1, 1, 0x1908, 0x1401, px);
    printf("linked %d, %d frames %dx%d: %lld us each, centre pixel %d,%d,%d (want 0,255,0)\n", ok, N, W, H, t / N / 1000, px[0], px[1], px[2]);
    return 0;
}
