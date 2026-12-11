#include <flutter/runtime_effect.glsl>
// Khoi cuon mem toi xop theo anh mau Tien duyet: tung dam khoi co khoi
// cuon xoay, mep toi, mat tren sang mat duoi toi (tu do bong the tich),
// troi noi cham quanh mep va day ban, giua man hinh trong han de nen go
// va la bai giu mau that. Ky thuat: ba lop puff mem lon chong nhau
// (sprite khoi thu tuc), moi puff bi erosion bang FBM xoay quanh tam
// (swirl) nen mep roi thanh tung soi cong mem, khong con la truong mat
// do FBM phu deu doc thanh man xam. Khong alpha san: ngoai dam khoi
// alpha bang 0 tuyet doi. Lop nay chi ve o nen ban, sau the/nut/chu/la
// (SmokeParticleEffect xep khoi duoi child), khong phu len giao dien.
// Uniforms (Dart set theo thu tu khai bao): uPhase, uResX, uResY,
// uIntensity. uPhase chay 0..2pi trong 120 giay roi lap: moi chuyen
// dong chi phu thuoc sin/cos(uPhase) va boi so nguyen cua no nen diem
// noi vong lap lien mach, khong giat.
uniform float uPhase;
uniform float uResX;
uniform float uResY;
uniform float uIntensity; out vec4 fragColor;

const float kAlphaFloor = 0.0;
const float kAlphaMax = 0.85;
const float kCentreClear = 0.24;

float hash21(vec2 p) {
  p = fract(p * vec2(123.34, 456.21));
  p += dot(p, p + 45.32);
  return fract(p.x * p.y);
}

float valueNoise(vec2 p) {
  vec2 cell = floor(p);
  vec2 f = fract(p);
  vec2 u = f * f * (3.0 - 2.0 * f);
  float a = hash21(cell);
  float b = hash21(cell + vec2(1.0, 0.0));
  float c = hash21(cell + vec2(0.0, 1.0));
  float d = hash21(cell + vec2(1.0, 1.0));
  return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

// FBM 3 octave cho chi tiet erosion trong tung puff.
float fbm(vec2 p) {
  float v = 0.0;
  float amp = 0.55;
  for (int i = 0; i < 3; i++) {
    v += amp * valueNoise(p);
    p = p * 2.03 + vec2(19.7, 7.3);
    amp *= 0.5;
  }
  return v;
}

vec2 rotate2(vec2 p, float a) {
  float c = cos(a);
  float s = sin(a);
  return mat2(c, -s, s, c) * p;
}

// Mot lop dam khoi: luoi puff mem jitter lon, ban kinh khac nhau, det
// ngang nhu dai khoi nam tren ban. Moi puff co tam troi vong cham,
// chi tiet FBM xoay quanh tam tao cau truc xoay cuon, erosion khoet
// lo va lam toi mep, do sang theo chieu doc cua puff (tren sang,
// bung toi) cong chi tiet noi bo de co khoi the tich.
// Tra ve vec2(alpha, shade).
vec2 puffLayer(vec2 p, float scale, vec2 drift, float seed) {
  vec2 g = p * scale + drift;
  vec2 cell = floor(g);
  float acc = 0.0;
  float shadeAcc = 0.0;
  for (int j = -1; j <= 1; j++) {
    for (int i = -1; i <= 1; i++) {
      vec2 c = cell + vec2(float(i), float(j));
      float h = hash21(c + seed);
      float h2 = hash21(c + seed + 31.7);
      vec2 center = c + 0.5 + (vec2(h, h2) - 0.5) * 0.8;
      center += 0.10 * vec2(sin(uPhase + h * 6.2831),
                             cos(uPhase + h2 * 6.2831));
      vec2 local = g - center;
      local.y *= 1.28;
      float radius = 0.50 + 0.42 * h2;
      float d = length(local) / radius;
      if (d < 1.25) {
        float shape = pow(smoothstep(1.0, 0.08, d), 1.12);
        float dir = h > 0.5 ? 1.0 : -1.0;
        float ang = (1.0 - clamp(d, 0.0, 1.0)) * 1.7 * dir + h * 6.2831
            + sin(uPhase + h * 6.2831) * 0.4 * dir;
        vec2 sp = rotate2(local, ang) * 2.15 + seed
            + vec2(sin(uPhase) * 0.3, cos(uPhase) * 0.2);
        float det = fbm(sp);
        float erode = smoothstep(0.22, 0.64, det * 0.85 + shape * 0.50);
        float a = shape * erode * (0.40 + 0.60 * h);
        float lit = clamp(0.70 - local.y * 1.05 + (det - 0.48) * 1.2,
                          0.0, 1.0);
        shadeAcc += lit * a;
        acc += a;
      }
    }
  }
  float alpha = 1.0 - exp(-acc * 1.85);
  float shade = acc > 0.001 ? shadeAcc / acc : 0.5;
  return vec2(alpha, shade);
}

void main() {
  vec2 res = vec2(uResX, uResY);
  vec2 uv = FlutterFragCoord().xy / res;
  float aspect = res.x / res.y;
  vec2 p = vec2((uv.x - 0.5) * aspect, uv.y - 0.5);

  // Ba lop sau truoc: dai khoi lon mem o xa, dam vua, dam nho gan.
  // Troi nguoc chieu nhau rat cham, deu tuan hoan theo uPhase.
  vec2 back = puffLayer(p, 1.15,
      vec2(sin(uPhase) * 0.35, cos(uPhase) * 0.14) + 3.1, 3.1);
  vec2 mid = puffLayer(p, 2.15,
      vec2(sin(uPhase + 1.7) * 0.5, cos(uPhase + 0.6) * 0.2) + 11.7, 11.7);
  vec2 front = puffLayer(p, 3.9,
      vec2(cos(uPhase + 0.4) * 0.65, sin(uPhase + 2.1) * 0.28) + 27.3, 27.3);

  // Anh mau: khoi quanh mep va day ban, giua trong han. Mask theo
  // khoang cach mep, cong dai khoi o day ban; giua chi con mot phan
  // rat nhe de dam khoi thinh thoang troi qua.
  float edge = max(abs(uv.x - 0.5) * 2.0, abs(uv.y - 0.5) * 2.0);
  float mask = mix(kCentreClear, 1.0, smoothstep(0.20, 0.96, edge));
  mask = max(mask, smoothstep(0.48, 0.98, uv.y) * 0.95);
  mask = max(mask, smoothstep(0.30, 0.02, uv.y) * 0.55);

  float combined = 1.0 - (1.0 - back.x * 0.58) * (1.0 - mid.x * 0.86)
      * (1.0 - front.x * 0.62);
  float alpha = clamp(uIntensity * combined * mask, kAlphaFloor, kAlphaMax);

  float wsum = back.x + mid.x + front.x;
  float shade = wsum > 0.001
      ? (back.y * back.x + mid.y * mid.x + front.y * front.x) / wsum
      : 0.5;
  // Mat tren am sang, bung khoi lanh toi: khoi the tich, khong bac mau
  // nen go vi alpha chi cao o loi dam va bang 0 o khoang trong.
  vec3 shadow = vec3(0.36, 0.42, 0.50);
  vec3 lit = vec3(0.80, 0.86, 0.92);
  vec3 color = mix(shadow, lit, pow(shade, 1.25));
  fragColor = vec4(color * alpha, alpha);
}
