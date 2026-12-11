// Khoi huong tram troi noi - fragment shader (SkSL) cho SmokeParticleEffect.
// Vet khoi MANH boc len uon luon nhu thap huong tram: 7 vet thua rai deu
// man hinh, loi sang ro + halo mem, KHONG phai mang suong mo loang gan
// vo hinh. Song uon + dom khoi chay len tren nen de yen vai giay la thay
// vet doi vi tri ro. Chu ky 24s/36s/18s/60s deu chia het vong 3600s cua
// controller Dart -> lap lien mach, khong nhay hinh khi quay vong.
// Do ro co san/tran ro rang (truoc uIntensity): loi vet dat san 0.18,
// khong bao gio vuot tran 0.32 nen khong che la bai/chu/bia sach.
// Uniforms (Dart set theo thu tu khai bao): uTime, uResX, uResY, uIntensity.

uniform float uTime;
uniform float uResX;
uniform float uResY;
uniform float uIntensity;

const float kWispAlphaFloor = 0.18;
const float kWispAlphaCeiling = 0.32;
const float kWispCoreWidth = 0.006;
const float kWispHaloWidth = 0.020;
const float kTwoPi = 6.2831853;

// Mot vet khoi huong: duong cong dung boc tu duoi len, uon luon cang len
// cao cang lech, loi manh o duoi va tan dan o tren.
float incenseWisp(vec2 uv, float aspect, float baseX, float seed) {
  float h = 1.0 - uv.y; // 0 o day man hinh, 1 o dinh
  float curl = sin(h * 5.2 - uTime * kTwoPi / 24.0 + seed * kTwoPi);
  float sway = sin(h * 2.3 - uTime * kTwoPi / 36.0 + seed * 9.0);
  float drift = sin(uTime * kTwoPi / 60.0 + seed * kTwoPi);
  float centerX = baseX
      + curl * 0.016 * (0.25 + h)
      + sway * 0.030 * h * h
      + drift * 0.018 * h;
  float dx = (uv.x - centerX) * aspect;
  float width = mix(kWispCoreWidth, 0.026, pow(h, 1.4));
  float core = exp(-dx * dx / (2.0 * width * width));
  float haloWidth = mix(kWispHaloWidth, 0.055, h);
  float halo = exp(-dx * dx / (2.0 * haloWidth * haloWidth)) * 0.32;
  // Dom khoi chay len tren doc vet: cho dam cho nhat di chuyen ro rang.
  float puffs = 0.62 + 0.38 * sin(h * 10.0 - uTime * kTwoPi / 18.0 + seed * 12.0);
  float envelope = smoothstep(0.0, 0.10, h)
      * (1.0 - 0.72 * smoothstep(0.55, 1.0, h));
  return (core * 0.92 + halo) * puffs * envelope;
}

void main() {
  vec2 uv = FlutterFragCoord().xy / vec2(uResX, uResY);
  float aspect = uResX / uResY;
  // 7 vet thua rai deu tu trai sang phai: thay ngay khi mo app o moi
  // man/panel, ca desktop lan dien thoai, ma van thua khong che noi dung.
  float wisps = incenseWisp(uv, aspect, 0.07, 0.11)
      + incenseWisp(uv, aspect, 0.21, 0.37)
      + incenseWisp(uv, aspect, 0.35, 0.63)
      + incenseWisp(uv, aspect, 0.50, 0.23)
      + incenseWisp(uv, aspect, 0.64, 0.79)
      + incenseWisp(uv, aspect, 0.78, 0.47)
      + incenseWisp(uv, aspect, 0.92, 0.91);
  float density = clamp(wisps, 0.0, 1.0);
  float alpha = (density * (kWispAlphaCeiling - kWispAlphaFloor)
        + kWispAlphaFloor * smoothstep(0.0, 0.60, density))
      * uIntensity;
  // Am o duoi nhu khoi tram, oai huong nhat o tren.
  vec3 warm = vec3(0.96, 0.89, 0.78);
  vec3 lavender = vec3(0.84, 0.80, 0.96);
  vec3 col = mix(warm, lavender, uv.y);
  fragColor = vec4(col, alpha);
}
