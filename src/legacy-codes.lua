-- Reads MM1 codes, which older versions made with LibDeflate and AceSerializer. Backups saved by
-- those versions are still in this format, so only reading is needed.
MegaMacroLegacyCodes = {}

local Alphabet = "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789()"
local SixBitValues = {}

for i=1, #Alphabet do
    SixBitValues[string.byte(Alphabet, i)] = i - 1
end

local Unescaped = { [122] = "\030", [123] = "\127", [124] = "~", [125] = "^" }

-- LibDeflate's EncodeForPrint: 6 bits per character, least significant bits first
local function ReadPrintable(text)
    local bytes = {}
    local cache, bitCount = 0, 0

    for i=1, #text do
        local value = SixBitValues[string.byte(text, i)]

        if not value then
            return nil
        end

        cache = cache + value * 2^bitCount
        bitCount = bitCount + 6

        while bitCount >= 8 do
            local byte = cache % 256
            bytes[#bytes + 1] = string.char(byte)
            cache = (cache - byte) / 256
            bitCount = bitCount - 8
        end
    end

    return table.concat(bytes)
end

local function Unescape(escape)
    local code = string.byte(escape, 2)
    return code < 122 and string.char(code - 64) or Unescaped[code]
end

-- AceSerializer's format: each value is "^" and a type letter, then its text
local function ReadValue(nextToken, control, data)
    if control == "^S" then
        return (string.gsub(data, "~.", Unescape))
    elseif control == "^N" then
        return assert(tonumber(data))
    elseif control == "^F" then
        local _, exponent = nextToken()
        return assert(tonumber(data)) * 2^assert(tonumber(exponent))
    elseif control == "^B" then
        return true
    elseif control == "^b" then
        return false
    elseif control == "^T" then
        local result = {}

        while true do
            local keyControl, keyData = nextToken()
            if keyControl == "^t" then
                return result
            end

            local key = assert(ReadValue(nextToken, keyControl, keyData))
            result[key] = ReadValue(nextToken, nextToken())
        end
    end

    error("unknown value")
end

-- Returns the code's contents (the text after "MM1:"), or nothing if it can't be read
function MegaMacroLegacyCodes.Read(text)
    local compressed = ReadPrintable(text)
    local isDecompressed, serialized = pcall(C_EncodingUtil.DecompressString, compressed or "", Enum.CompressionMethod.Deflate)

    if not isDecompressed or type(serialized) ~= "string" then
        return nil
    end

    local nextToken = string.gmatch(string.gsub(serialized, "[%c ]", ""), "(^.)([^^]*)")

    if nextToken() ~= "^1" then
        return nil
    end

    local isRead, payload = pcall(ReadValue, nextToken, nextToken())
    return isRead and payload or nil
end
