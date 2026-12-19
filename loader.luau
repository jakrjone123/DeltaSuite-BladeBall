-- DeltaSuite Loader for Blade Ball (Precision Auto Parry + Clash + Curve + Visualizer + ESP)
local RAW_URL = "https://raw.githubusercontent.com/jakrjone123/DeltaSuite-BladeBall/main/BladeBall.luau"

local ok, source = pcall(function()
    return game:HttpGet(RAW_URL .. "?cb=" .. tostring(os.time()))
end)

if not ok or type(source) ~= "string" or #source == 0 then
    warn("[DeltaSuite BB] No se pudo descargar el script: " .. tostring(source))
    return
end

local fn, err = loadstring(source)
if not fn then
    warn("[DeltaSuite BB] Error de compilación: " .. tostring(err))
    return
end

fn()
