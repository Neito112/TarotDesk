// Suong mu lien tuc - fragment shader (SkSL) cho SmokeParticleEffect.
// fbm value noise 4 octave + domain-warp nhe, chuyen dong CHAM.
// Dam o duoi, nhat dan len tren; mau oai huong nhat, mo thap.
// Uniforms (Dart set theo thu tu khai bao): uTime, uResX, uResY.

uniform float uTime;
uniform float uResX;
uniform float uResY; uniform float uIntensity;

float hash(vec2 p) {
  p = fract(p * vec2(123.34, 456.21));
    p += dot(p, p + 45.32);
      return fract(p.x * p.y);
      }

      float noise(vec2 p) {
        vec2 i = floor(p);
          vec2 f = fract(p);
            vec2 u = f * f * (3.0 - 2.0 * f);
              float a = hash(i);
                float b = hash(i + vec2(1.0, 0.0));
                  float c = hash(i + vec2(0.0, 1.0));
                    float d = hash(i + vec2(1.0, 1.0));
                      return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
                      }

                      float fbm(vec2 p) {
                      float v = 0.0;
                      float a = 0.5;
                      for (int i = 0; i < 4; i++) {
                      v += a * noise(p);
                      p = p * 2.03 + vec2(19.19, 7.7);
                      a *= 0.5;
                      }
                      return v;
                      }

                      vec4 main(vec2 fragCoord) {
                      vec2 uv = fragCoord / vec2(uResX, uResY);
                      vec2 p = uv;
                      p.x *= uResX / uResY;
                      // Chuyen dong CHAM: thoi gian nhan 0.02.
                      float t = uTime * 0.18; /* seamless continuous drift, visible in seconds */
                      // Domain-warp nhe: 2 lan fbm lam vet khoi uon luon.
                      vec2 q = vec2(
                      fbm(p * 1.6 + vec2(t * 0.6, 0.0)),
                      fbm(p * 1.6 + vec2(0.0, t * 0.4))
                      );
                      float f = fbm(p * 1.6 + q * 0.9 + vec2(t * 0.35, -t * 0.15));
                      // Dam o duoi (y tang xuong duoi nen uv.y = 1 o day), nhat dan len tren.
                      float vertical = uv.y;
                      float f2 = fbm(p * 2.7 - q * 0.7 + vec2(-t * 0.5, t * 0.3)); float mist = (smoothstep(0.22, 0.78, f) * 0.85 + smoothstep(0.26, 0.82, f2) * 0.55) * (0.62 + 0.48 * vertical);
                      // Mau oai huong nhat, do mo tong thap.
                      vec3 col = vec3(0.78, 0.80, 0.92);
                      float alpha = clamp(mist * 0.22, 0.0, 0.26) * uIntensity;
                      return vec4(col, alpha);
                      }
