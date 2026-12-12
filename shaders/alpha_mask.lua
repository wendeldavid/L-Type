-- Usa o canal vermelho da textura `mask` como alfa da imagem desenhada
return [[
uniform Image mask;

vec4 effect(vec4 color, Image tex, vec2 uv, vec2 screen_coords) {
    vec4 pixel = Texel(tex, uv);
    pixel.a = Texel(mask, uv).r;
    return pixel * color;
}
]]
