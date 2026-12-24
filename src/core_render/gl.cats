#ifndef ANTH_GL_CATS
#define ANTH_GL_CATS

#define GL_GLEXT_PROTOTYPES 1
#include <GL/gl.h>
#include <stdint.h>
#include <pthread.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static const char *anth_vs_src =
  "#version 330 core\n"
  "layout(location=0) in vec2 a_pos;\n"
  "layout(location=1) in vec4 a_col;\n"
  "layout(location=2) in vec2 a_uv;\n"
  "uniform vec2 u_view;\n"
  "out vec4 v_col;\n"
  "out vec2 v_uv;\n"
  "void main() {\n"
  "  float x = a_pos.x / u_view.x * 2.0 - 1.0;\n"
  "  float y = 1.0 - a_pos.y / u_view.y * 2.0;\n"
  "  gl_Position = vec4(x, y, 0.0, 1.0);\n"
  "  v_col = a_col;\n"
  "  v_uv = a_uv;\n"
  "}\n";

static const char *anth_fs_src =
  "#version 330 core\n"
  "in vec4 v_col;\n"
  "in vec2 v_uv;\n"
  "uniform sampler2D u_tex;\n"
  "uniform int u_mode;\n"
  "out vec4 frag;\n"
  "void main() {\n"
  /* u = -1 marks a solid vertex, which may sit in a textured batch (u0.hats). */
  "  if (v_uv.x < -0.5) {\n"
  "    frag = v_col;\n"
  "  } else if (u_mode == 1) {\n"
  "    float a = texture(u_tex, v_uv).r;\n"
  "    frag = vec4(v_col.rgb, v_col.a * a);\n"
  "  } else if (u_mode == 2) {\n"
  "    frag = v_col * texture(u_tex, v_uv);\n"
  "  } else {\n"
  "    frag = v_col;\n"
  "  }\n"
  "}\n";

static const char *anth_blur_fs_src =
  "#version 330 core\n"
  "in vec4 v_col;\n"
  "in vec2 v_uv;\n"
  "uniform sampler2D u_tex;\n"
  "uniform vec2 u_pixel;\n"
  "out vec4 frag;\n"
  "void main() {\n"
  "  vec4 sum = vec4(0.0);\n"
  "  for (int y = -4; y <= 4; ++y) {\n"
  "    for (int x = -4; x <= 4; ++x) {\n"
  "      sum += texture(u_tex, v_uv + vec2(x, y) * u_pixel);\n"
  "    }\n"
  "  }\n"
  "  frag = v_col * (sum / 81.0);\n"
  "}\n";

static const char *anth_rect_fs_src =
  "#version 330 core\n"
  "in vec4 v_col;\n"
  "in vec2 v_uv;\n"
  "uniform vec2 u_size;\n"
  "uniform vec4 u_radii;\n"
  "uniform vec4 u_border_col;\n"
  "uniform vec4 u_params;\n"
  "out vec4 frag;\n"
  "void main() {\n"
  "  vec2 half_sz = 0.5 * u_size;\n"
  "  vec2 p = v_uv - half_sz;\n"
  "  float r_top = (p.x < 0.0) ? u_radii.x : u_radii.y;\n"
  "  float r_bot = (p.x < 0.0) ? u_radii.w : u_radii.z;\n"
  "  float rad = clamp((p.y < 0.0) ? r_top : r_bot, 0.0, min(half_sz.x, half_sz.y));\n"
  "  vec2 q = abs(p) - (half_sz - vec2(rad));\n"
  "  float sdf = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - rad;\n"
  "  float soft = u_params.y;\n"
  "  float outer_a = (soft <= 1.0) ? (1.0 - smoothstep(-0.5, 0.5, sdf)) : (1.0 - smoothstep(-0.5 * soft, soft, sdf));\n"
  "  float bth = u_params.x;\n"
  "  if (bth > 0.0) {\n"
  "    float inner_a = 1.0 - smoothstep(-bth - 0.5, -bth + 0.5, sdf);\n"
  "    float ba = clamp(1.0 - inner_a, 0.0, 1.0) * u_border_col.a;\n"
  "    float out_a = ba + v_col.a * (1.0 - ba);\n"
  "    vec3 out_rgb = (out_a > 0.0001) ? ((u_border_col.rgb * ba + v_col.rgb * v_col.a * (1.0 - ba)) / out_a) : vec3(0.0);\n"
  "    frag = vec4(out_rgb, out_a * outer_a);\n"
  "  } else {\n"
  "    frag = vec4(v_col.rgb, v_col.a * outer_a);\n"
  "  }\n"
  "}\n";

static unsigned anth_compile(GLenum type, const char *src) {
  GLuint s = glCreateShader(type);
  glShaderSource(s, 1, &src, 0);
  glCompileShader(s);
  GLint ok = 0;
  glGetShaderiv(s, GL_COMPILE_STATUS, &ok);
  if (!ok) {
    char log[1024];
    glGetShaderInfoLog(s, 1024, 0, log);
    fprintf(stderr, "event=shader_compile status=failed log=\"%s\"\n", log);
  }
  return s;
}

static inline unsigned anth_link_program(const char *fragment_src) {
  GLuint vs = anth_compile(GL_VERTEX_SHADER, anth_vs_src);
  GLuint fs = anth_compile(GL_FRAGMENT_SHADER, fragment_src);
  GLuint p = glCreateProgram();
  glAttachShader(p, vs);
  glAttachShader(p, fs);
  glLinkProgram(p);
  GLint ok = 0;
  glGetProgramiv(p, GL_LINK_STATUS, &ok);
  if (!ok) {
    char log[1024];
    glGetProgramInfoLog(p, 1024, 0, log);
    fprintf(stderr, "event=program_link status=failed log=\"%s\"\n", log);
  }
  glDeleteShader(vs);
  glDeleteShader(fs);
  return p;
}

static inline unsigned anth_make_program(void) {
  return anth_link_program(anth_fs_src);
}

static inline unsigned anth_make_blur_program(void) {
  return anth_link_program(anth_blur_fs_src);
}

static inline unsigned anth_make_rect_program(void) {
  return anth_link_program(anth_rect_fs_src);
}

static inline int anth_uloc(unsigned prog, const char *name) {
  return glGetUniformLocation(prog, name);
}

static inline void anth_attrib(unsigned index, int size, int stride, int off) {
  glVertexAttribPointer(index, size, GL_FLOAT, GL_FALSE, stride, (void *)(intptr_t)off);
}

static inline float anth_rf(unsigned c) { return ((c >> 24) & 255) / 255.f; }
static inline float anth_gf(unsigned c) { return ((c >> 16) & 255) / 255.f; }
static inline float anth_bf(unsigned c) { return ((c >> 8) & 255) / 255.f; }
static inline float anth_af(unsigned c) { return (c & 255) / 255.f; }

#endif
