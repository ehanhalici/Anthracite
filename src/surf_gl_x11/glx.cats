#ifndef ANTH_GLX_CATS
#define ANTH_GLX_CATS

#include <X11/Xlib.h>
#include <X11/Xutil.h>
#include <GL/gl.h>
#include <GL/glx.h>

static inline int anth_choose_fb(Display *dpy, int screen,
    void **fb, void **visual, void **vi_keep, void **list, int *depth) {
  int attribs[] = {
    GLX_X_RENDERABLE, True,
    GLX_DRAWABLE_TYPE, GLX_WINDOW_BIT,
    GLX_RENDER_TYPE, GLX_RGBA_BIT,
    GLX_X_VISUAL_TYPE, GLX_TRUE_COLOR,
    GLX_RED_SIZE, 8,
    GLX_GREEN_SIZE, 8,
    GLX_BLUE_SIZE, 8,
    GLX_ALPHA_SIZE, 8,
    GLX_DEPTH_SIZE, 0,
    GLX_DOUBLEBUFFER, True,
    None
  };
  int n = 0;
  GLXFBConfig *fbs = glXChooseFBConfig(dpy, screen, attribs, &n);
  if (!fbs || n <= 0) return 0;
  XVisualInfo *vi = glXGetVisualFromFBConfig(dpy, fbs[0]);
  if (!vi) { XFree(fbs); return 0; }
  *fb = fbs[0];
  *visual = vi->visual;
  *vi_keep = vi;
  *list = fbs;
  *depth = vi->depth;
  return 1;
}

#ifndef GLX_CONTEXT_MAJOR_VERSION_ARB
#define GLX_CONTEXT_MAJOR_VERSION_ARB 0x2091
#define GLX_CONTEXT_MINOR_VERSION_ARB 0x2092
#define GLX_CONTEXT_PROFILE_MASK_ARB 0x9126
#define GLX_CONTEXT_CORE_PROFILE_BIT_ARB 0x00000001
#endif

static inline void *anth_create_ctx(Display *dpy, void *fb) {
  typedef GLXContext (*fn_t)(Display *, GLXFBConfig, GLXContext, Bool, const int *);
  fn_t fn = (fn_t)glXGetProcAddressARB((const GLubyte *)"glXCreateContextAttribsARB");
  if (!fn) return 0;
  int attribs[] = {
    GLX_CONTEXT_MAJOR_VERSION_ARB, 3,
    GLX_CONTEXT_MINOR_VERSION_ARB, 3,
    GLX_CONTEXT_PROFILE_MASK_ARB, GLX_CONTEXT_CORE_PROFILE_BIT_ARB,
    None
  };
  return fn(dpy, (GLXFBConfig)fb, 0, True, attribs);
}

static inline int anth_make_current(Display *dpy, unsigned long win, void *ctx) {
  return glXMakeCurrent(dpy, (GLXDrawable)win, (GLXContext)ctx);
}
static inline void anth_swap(Display *dpy, unsigned long win) {
  glXSwapBuffers(dpy, (GLXDrawable)win);
}
static inline void anth_destroy_ctx(Display *dpy, void *ctx) {
  if (ctx) glXDestroyContext(dpy, (GLXContext)ctx);
}

#endif
