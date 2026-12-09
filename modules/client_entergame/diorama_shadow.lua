-- Sombra da montanha flutuante da selecao de personagem.
--
-- E calculada a partir dos tiles do diorama_map.lua quando a tela abre, entao sempre tem o formato
-- da montanha, mesmo depois de trocar o mapa: marca os tiles ocupados numa mascara pequena, borra e
-- entrega a mascara ao cliente como um PNG (preto + transparencia) montado na memoria.
local CELL = 4 -- pixels de tela por pixel da mascara (depois do borrao os degraus nao aparecem)
local ALPHA = 175 / 255 -- densidade
local BLUR = 4 -- raio de cada passada do borrao, em pixels da mascara (3 passadas ~ gaussiana)
local DROP = 40 -- quanto a sombra desce, em pixels de tela
local PAD = 80 -- folga em volta para o borrao
local RIM = 0.4 -- tile so com borda de terreno: fracao coberta, do lado encostado na montanha

local bxor, band, rshift = bit.bxor, bit.band, bit.rshift
local schar, sbyte, floor, min, max = string.char, string.byte, math.floor, math.min, math.max
local cached

-- tile so com bordas (isGroundBorder): o desenho ocupa so o lado encostado num tile cheio
local function isRim(ids)
    for _, id in ipairs(ids) do
        local tt = g_things.getThingType(id, ThingCategoryItem)
        if not tt or not tt:isGroundBorder() then
            return false
        end
    end
    return true
end

local function buildMask(map, tileSize)
    local size = tileSize / CELL
    local pad = PAD / CELL
    local w, h = map.width * size + pad * 2, map.height * size + pad * 2
    local mask = {}
    for i = 1, w * h do mask[i] = 0 end

    local function fill(x1, y1, x2, y2)
        for y = floor(y1), floor(y2) - 1 do
            for x = floor(x1), floor(x2) - 1 do
                mask[y * w + x + 1] = 1
            end
        end
    end

    local full, rims = {}, {}
    for _, tile in ipairs(map.tiles) do
        local key = tile[2] * 1000 + tile[1]
        if not isRim(tile[3]) then
            full[key] = true
            rims[key] = nil
            local x, y = pad + tile[1] * size, pad + tile[2] * size
            fill(x, y, x + size, y + size)
        elseif not full[key] then
            rims[key] = tile
        end
    end
    -- bordas: faixa de RIM do tile do lado de cada vizinho cheio
    local r = floor(size * RIM)
    for _, tile in pairs(rims) do
        local x, y = pad + tile[1] * size, pad + tile[2] * size
        for dy = -1, 1 do
            for dx = -1, 1 do
                if full[(tile[2] + dy) * 1000 + tile[1] + dx] then
                    fill(dx == 1 and x + size - r or x, dy == 1 and y + size - r or y,
                        dx == -1 and x + r or x + size, dy == -1 and y + r or y + size)
                end
            end
        end
    end
    return mask, w, h
end

-- borrao de caixa numa direcao (step 1 = horizontal, w = vertical)
local function blurPass(src, lines, length, lineStep, step)
    local out = {}
    local n = BLUR * 2 + 1
    for line = 0, lines - 1 do
        local base = line * lineStep + 1
        local sum = 0
        for i = 0, min(BLUR, length - 1) do sum = sum + src[base + i * step] end
        for i = 0, length - 1 do
            out[base + i * step] = sum / n
            if i + BLUR + 1 < length then sum = sum + src[base + (i + BLUR + 1) * step] end
            if i - BLUR >= 0 then sum = sum - src[base + (i - BLUR) * step] end
        end
    end
    return out
end

local crcTable
local function crc32(data)
    if not crcTable then
        crcTable = {}
        for i = 0, 255 do
            local c = i
            for _ = 1, 8 do
                c = band(c, 1) == 1 and bxor(rshift(c, 1), 0xEDB88320) or rshift(c, 1)
            end
            crcTable[i] = c
        end
    end
    local c = -1
    for i = 1, #data do
        c = bxor(crcTable[band(bxor(c, sbyte(data, i)), 255)], rshift(c, 8))
    end
    return bxor(c, -1)
end

local function be32(n)
    return schar(band(rshift(n, 24), 255), band(rshift(n, 16), 255), band(rshift(n, 8), 255), band(n, 255))
end

local function chunk(kind, data)
    return be32(#data) .. kind .. data .. be32(crc32(kind .. data))
end

-- PNG RGBA sem compressao (blocos "stored" do deflate)
local function encodePng(mask, w, h)
    local pixel = {}
    for a = 0, 255 do pixel[a] = schar(0, 0, 0, a) end
    local rows = {}
    for y = 0, h - 1 do
        local row = { '\0' }
        for x = 1, w do
            row[x + 1] = pixel[max(0, min(255, floor(mask[y * w + x] * ALPHA * 255 + 0.5)))]
        end
        rows[y + 1] = table.concat(row)
    end
    local raw = table.concat(rows)

    local a, b = 1, 0
    for i = 1, #raw do
        a = (a + sbyte(raw, i)) % 65521
        b = (b + a) % 65521
    end
    local blocks = { '\120\1' }
    for pos = 1, #raw, 65535 do
        local part = raw:sub(pos, pos + 65534)
        local len = #part
        blocks[#blocks + 1] = schar(pos + 65535 > #raw and 1 or 0, len % 256, floor(len / 256),
            255 - len % 256, 255 - floor(len / 256)) .. part
    end
    blocks[#blocks + 1] = schar(floor(b / 256), b % 256, floor(a / 256), a % 256)

    return '\137PNG\r\n\26\n' .. chunk('IHDR', be32(w) .. be32(h) .. '\8\6\0\0\0') ..
        chunk('IDAT', table.concat(blocks)) .. chunk('IEND', '')
end

-- retangulo que a montanha realmente ocupa dentro do painel do diorama, em pixels de tela
function dioramaBounds(map, tileSize)
    local mask, w, h = buildMask(map, tileSize)
    local x1, y1, x2, y2 = w, h, 0, 0
    for y = 0, h - 1 do
        for x = 0, w - 1 do
            if mask[y * w + x + 1] > 0 then
                x1, x2 = min(x1, x), max(x2, x + 1)
                y1, y2 = min(y1, y), max(y2, y + 1)
            end
        end
    end
    return { left = x1 * CELL - PAD, top = y1 * CELL - PAD, right = x2 * CELL - PAD, bottom = y2 * CELL - PAD }
end

-- monta a sombra no widget, que fica centralizado no diorama
function applyDioramaShadow(widget, map, tileSize)
    if not cached then
        local mask, w, h = buildMask(map, tileSize)
        for _ = 1, 3 do
            mask = blurPass(mask, h, w, w, 1)
            mask = blurPass(mask, w, h, 1, w)
        end
        cached = { image = base64.encode(encodePng(mask, w, h)), width = w * CELL, height = h * CELL }
    end
    widget:setSize({ width = cached.width, height = cached.height })
    widget:setMarginTop(DROP)
    widget:setImageSource(cached.image, true)
end
