// Probe the DRM-matched EGL device used by Hyprland 0.57 (render/OpenGL.cpp).
// A working surfaceless or GBM display alone does not establish that it works.
#include <EGL/egl.h>
#include <EGL/eglext.h>
#include <GLES3/gl3.h>
#include <stdio.h>
#include <string.h>

static int failed(const char *operation) {
    fprintf(stderr, "amber-egl: %s failed (EGL %#x)\n", operation, eglGetError());
    return 1;
}

static int check_display(EGLDisplay display) {
    if (!eglInitialize(display, NULL, NULL))
        return failed("eglInitialize");
    if (!eglBindAPI(EGL_OPENGL_ES_API))
        return failed("eglBindAPI");

    const char *extensions = eglQueryString(display, EGL_EXTENSIONS);
    if (!extensions)
        return failed("eglQueryString");

    EGLint attrs[11];
    int i = 0;
    if (strstr(extensions, "EGL_IMG_context_priority")) {
        attrs[i++] = EGL_CONTEXT_PRIORITY_LEVEL_IMG;
        attrs[i++] = EGL_CONTEXT_PRIORITY_HIGH_IMG;
    }
    if (strstr(extensions, "EGL_EXT_create_context_robustness")) {
        attrs[i++] = EGL_CONTEXT_OPENGL_RESET_NOTIFICATION_STRATEGY_EXT;
        attrs[i++] = EGL_LOSE_CONTEXT_ON_RESET_EXT;
    }
    if (strstr(extensions, "EGL_KHR_context_flush_control")) {
        attrs[i++] = EGL_CONTEXT_RELEASE_BEHAVIOR_KHR;
        attrs[i++] = EGL_CONTEXT_RELEASE_BEHAVIOR_NONE_KHR;
    }
    attrs[i++] = EGL_CONTEXT_MAJOR_VERSION;
    attrs[i++] = 3;
    attrs[i++] = EGL_CONTEXT_MINOR_VERSION;
    attrs[i] = 2;
    attrs[i + 1] = EGL_NONE;
    EGLContext context = eglCreateContext(display, EGL_NO_CONFIG_KHR, EGL_NO_CONTEXT, attrs);
    if (context == EGL_NO_CONTEXT) {
        attrs[i] = 0;
        context = eglCreateContext(display, EGL_NO_CONFIG_KHR, EGL_NO_CONTEXT, attrs);
    }
    if (context == EGL_NO_CONTEXT)
        return failed("eglCreateContext (GLES 3.2 and 3.0)");
    if (!eglMakeCurrent(display, EGL_NO_SURFACE, EGL_NO_SURFACE, context))
        return failed("eglMakeCurrent");

    const char *gl_ext = (const char *)glGetString(GL_EXTENSIONS);
    fprintf(stderr, "amber-egl: %s, %s\n", glGetString(GL_RENDERER), glGetString(GL_VERSION));
    if (!gl_ext || !strstr(gl_ext, "GL_EXT_texture_format_BGRA8888")) {
        fprintf(stderr, "amber-egl: missing GL_EXT_texture_format_BGRA8888\n");
        return 1;
    }
    return 0;
}

int main(int argc, char **argv) {
    if (argc != 2)
        return 2;
    PFNEGLQUERYDEVICESEXTPROC devices = (PFNEGLQUERYDEVICESEXTPROC)eglGetProcAddress("eglQueryDevicesEXT");
    PFNEGLQUERYDEVICESTRINGEXTPROC query = (PFNEGLQUERYDEVICESTRINGEXTPROC)eglGetProcAddress("eglQueryDeviceStringEXT");
    PFNEGLGETPLATFORMDISPLAYEXTPROC platform = (PFNEGLGETPLATFORMDISPLAYEXTPROC)eglGetProcAddress("eglGetPlatformDisplayEXT");
    EGLDeviceEXT device[16];
    EGLint count = 0;
    if (!devices || !query || !platform || !devices(16, device, &count))
        return failed("EGL device enumeration");

    for (int i = 0; i < count; ++i) {
        const char *path = query(device[i], EGL_DRM_DEVICE_FILE_EXT);
        if (!path || strcmp(path, argv[1]))
            continue;
        EGLDisplay display = platform(EGL_PLATFORM_DEVICE_EXT, device[i], NULL);
        if (display == EGL_NO_DISPLAY)
            return failed("eglGetPlatformDisplayEXT");
        int result = check_display(display);
        eglTerminate(display);
        return result;
    }
    // With no matching EGL device, Hyprland itself selects GBM.
    fprintf(stderr, "amber-egl: no EGL device for %s, leaving GBM selection to Hyprland\n", argv[1]);
    return 2;
}
