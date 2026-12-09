uniform sampler2D u_Tex0;
varying vec2 v_TexCoord;
// tamanho da textura em pixels, tirado da matriz que o cliente ja usa para normalizar
// as coordenadas (serve para o framebuffer do mapa e para os blocos do minimapa)
uniform highp mat3 u_TextureMatrix;

vec2 SRC;

float diff(vec3 a, vec3 b) {
  vec3 d = a - b;
  float y = dot(d, vec3(0.299, 0.587, 0.114));
  float u = dot(d, vec3(-0.169, -0.331, 0.5));
  float v = dot(d, vec3(0.5, -0.419, -0.081));
  return 48.0 * abs(y) + 7.0 * abs(u) + 6.0 * abs(v);
}
bool eq(vec3 a, vec3 b) { return diff(a, b) < 1.6; }
vec3 px(vec2 c, vec2 o) { return texture2D(u_Tex0, (c + o + 0.5) / SRC).rgb; }

void main() {
  SRC = 1.0 / abs(vec2(u_TextureMatrix[0][0], u_TextureMatrix[1][1]));
  vec2 p = v_TexCoord * SRC - 0.5;
  vec2 c = floor(p + 0.5);
  vec2 f = p - c + 0.5;            // posicao dentro do texel, 0..1
  vec3 E = px(c, vec2(0.0));
  // gira o problema para o quadrante em que o fragmento esta
  vec2 dir = vec2(f.x < 0.5 ? -1.0 : 1.0, f.y < 0.5 ? -1.0 : 1.0);
  vec2 g = vec2(f.x < 0.5 ? f.x : 1.0 - f.x, f.y < 0.5 ? f.y : 1.0 - f.y);
  vec3 H = px(c, vec2(dir.x, 0.0));     // vizinho horizontal
  vec3 V = px(c, vec2(0.0, dir.y));     // vizinho vertical
  vec3 D = px(c, dir);                  // diagonal
  vec3 Ho = px(c, vec2(-dir.x, 0.0));
  vec3 Vo = px(c, vec2(0.0, -dir.y));
  vec3 res = E;
  if (eq(H, V) && !eq(E, H) && !eq(H, Vo) && !eq(V, Ho)) {
    // borda diagonal: linha g.x + g.y = 0.5 (canto do texel), suavizada
    float w = max(fwidth(p.x), 0.0001) * 0.75;
    float a = 1.0 - smoothstep(0.5 - w, 0.5 + w, g.x + g.y);
    if (!eq(E, D)) a = max(a, 1.0 - smoothstep(0.7 - w, 0.7 + w, g.x + g.y));
    res = mix(E, (H + V) * 0.5, a);
  }
  gl_FragColor = vec4(res, 1.0);
}
