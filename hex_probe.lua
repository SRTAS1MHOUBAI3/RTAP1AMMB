-- hex_probe.lua — 只读探测，不修改任何游戏状态、不碰 LarpZero.lua
-- 用法：进游戏后执行本脚本，输出在 console；结果同时写入剪贴板
-- 目标：确认 dye 数据的来源、可用 hook 点、以及是否存在“上传带颜色物品”的通道

local REPORT = {}
local function log(s)
    local line = tostring(s)
    table.insert(REPORT, line)
    print("[hex] " .. line)
end

local function safe(label, fn)
    local ok, err = pcall(fn)
    if not ok then log("!! " .. label .. " ERROR: " .. tostring(err)) end
    return ok
end

log("=== 1. executor capabilities ===")
for _, name in ipairs({
    "hookfunc", "hookfunction", "newcclosure", "restorefunc", "restorefunction",
    "ishooked", "isfunctionhooked", "is_hooked", "is_function_hooked",
    "getupvalue", "getupvalues", "setclipboard", "debug"
}) do
    local has = _G[name] ~= nil or (type(debug) == "table" and debug[name] ~= nil)
    log("  " .. name .. " = " .. tostring(has))
end

local RS = game:GetService("ReplicatedStorage")
local Remotes = RS:FindFirstChild("Remotes")

log("=== 2. remotes matching dye/color/cosmetic keywords ===")
if not Remotes then
    log("  !! Remotes folder not found")
else
    local keys = {
        "dye", "color", "colour", "cosmetic", "custom", "paint", "skin",
        "set", "style", "outfit", "design", "recycle", "claim", "reward",
        "prize", "hatch", "equip", "save", "update", "inventory", "proof"
    }
    local hits = {}
    for _, obj in ipairs(Remotes:GetDescendants()) do
        local name = string.lower(obj.Name)
        for _, key in ipairs(keys) do
            if string.find(name, key, 1, true) then
                table.insert(hits, "  " .. obj:GetFullName() .. " [" .. obj.ClassName .. "]")
                break
            end
        end
    end
    table.sort(hits)
    for _, line in ipairs(hits) do log(line) end
    log("  matched " .. #hits .. " remotes")

    local tops = {}
    for _, obj in ipairs(Remotes:GetChildren()) do
        table.insert(tops, obj.Name)
    end
    table.sort(tops)
    log("  top-level remotes: " .. table.concat(tops, ", "))
end

log("=== 3. Profile_GetCosmetics sample structure ===")
if Remotes then
    safe("Profile_GetCosmetics", function()
        local fn = Remotes:FindFirstChild("Profile_GetCosmetics")
        if not (fn and fn:IsA("RemoteFunction")) then
            log("  !! not found or not a RemoteFunction")
            return
        end
        local result = fn:InvokeServer()
        if type(result) ~= "table" then
            log("  returned " .. type(result))
            return
        end
        log("  item count = " .. tostring(#result))
        local first = result[1]
        if type(first) ~= "table" then return end
        for k, v in pairs(first) do
            local tv = type(v)
            local detail = ""
            if tv == "table" then
                local sub = {}
                for sk, sv in pairs(v) do
                    table.insert(sub, tostring(sk) .. "=" .. tostring(sv))
                end
                detail = " {" .. table.concat(sub, ", ") .. "}"
            else
                detail = " = " .. tostring(v)
            end
            log("  field " .. tostring(k) .. " : " .. tv .. detail)
        end
    end)
end

log("=== 4. hook LootReceived._DisplayItem — claim items during this window ===")
local hookfn = hookfunc or hookfunction
local newc = newcclosure or function(f) return f end
local restore = restorefunc or restorefunction
local checkhook = ishooked or isfunctionhooked or is_hooked or is_function_hooked

if not hookfn then
    log("  !! hookfunction unavailable, skipping")
else
    local Client = RS:FindFirstChild("Client")
    if not Client then
        log("  !! Client folder not found")
    else
        safe("hook display", function()
            local GuiMod = require(Client:WaitForChild("Gui", 5))
            if type(GuiMod) ~= "table" or type(GuiMod.Get) ~= "function" then
                log("  !! require(Client.Gui) returned " .. type(GuiMod))
                return
            end
            local loot = GuiMod:Get("LootReceived")
            if type(loot) ~= "table" or type(loot._DisplayItem) ~= "function" then
                log("  !! _DisplayItem not found")
                return
            end

            local calls = 0
            local function dump(value, depth, prefix)
                if depth > 2 or type(value) ~= "table" then return end
                for k, v in pairs(value) do
                    local tv = type(v)
                    local line = "  " .. prefix .. tostring(k) .. " : " .. tv
                    if tv == "Color3" then
                        local okhex, hex = pcall(function() return v:ToHex() end)
                        line = line .. " = #" .. tostring(okhex and hex or v)
                    elseif tv == "table" then
                        local sub = {}
                        for sk, sv in pairs(v) do
                            if type(sv) ~= "table" then
                                table.insert(sub, tostring(sk) .. "=" .. tostring(sv))
                            end
                        end
                        line = line .. " {" .. table.concat(sub, ", ") .. "}"
                    else
                        line = line .. " = " .. tostring(v)
                    end
                    log(line)
                    if tv == "table" then dump(v, depth + 1, prefix .. "  ") end
                end
            end

            local original = hookfn(loot._DisplayItem, newc(function(...)
                calls += 1
                if calls <= 10 then
                    log("  --- _DisplayItem call #" .. calls .. " ---")
                    local args = table.pack(...)
                    for i = 1, args.n do
                        dump(args[i], 0, "arg" .. i .. ".")
                    end
                end
                return original(...)
            end))

            log("  hook installed. Claim 3-5 items now. Auto-removes in 60s.")
            task.delay(60, function()
                if restore and (not checkhook or checkhook(loot._DisplayItem)) then
                    pcall(restore, original)
                end
                log("  hook removed. total calls: " .. calls)
            end)
        end)
    end
end

if setclipboard then pcall(setclipboard, table.concat(REPORT, "\n")) end
log("=== done — paste console output back ===")
