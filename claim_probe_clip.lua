-- claim_probe_clip.lua — 纯只读 + 实时写剪贴板
-- 执行后剪贴板立即有内容，并随每条事件实时更新，随时 Ctrl+V 都能拿到最新结果
-- 无 hook，不会卡按钮

local REPORT = {}
local function flushClipboard()
    local text = table.concat(REPORT, "\n")
    pcall(function()
        local fn = setclipboard
            or (type(_G) == "table" and _G.setclipboard)
            or (getfenv and getfenv() and getfenv().setclipboard)
        if fn then fn(text) end
    end)
end

local function log(s)
    local line = tostring(s)
    table.insert(REPORT, line)
    print("[claim] " .. line)
    flushClipboard()
end

local function brief(v, depth)
    depth = depth or 0
    if depth > 1 then return "..." end
    local tv = type(v)
    if tv == "nil" then return "nil" end
    if tv == "number" or tv == "string" or tv == "boolean" then
        local s = tostring(v)
        if #s > 40 then s = s:sub(1, 40) .. "..." end
        return tv .. "(" .. s .. ")"
    end
    if tv == "Color3" then
        local ok, hex = pcall(function() return v:ToHex() end)
        return "Color3(#" .. tostring(ok and hex or v) .. ")"
    end
    if tv == "Instance" then return "Inst(" .. v.Name .. ")" end
    if tv == "table" then
        local keys = {}
        local n = 0
        for k, val in pairs(v) do
            n += 1
            if n > 20 then table.insert(keys, "..."); break end
            local sub = ""
            if depth == 0 and type(val) == "table" then
                local inner = {}
                local m = 0
                for ik, iv in pairs(val) do
                    m += 1
                    if m > 12 then table.insert(inner, "..."); break end
                    table.insert(inner, tostring(ik) .. "=" .. brief(iv, 1))
                end
                sub = "{" .. table.concat(inner, ",") .. "}"
            end
            table.insert(keys, tostring(k) .. sub)
        end
        return "tbl[" .. table.concat(keys, ",") .. "]"
    end
    return tv
end

log("=== 探测已启动，剪贴板实时更新中 ===")
log("=== 请领取 3-5 件带 Dye Color 标注的饰品/装扮/坐骑，然后 Ctrl+V ===")

local RS = game:GetService("ReplicatedStorage")
local Remotes = RS:WaitForChild("Remotes", 5)
if not Remotes then log("!! Remotes not found"); return end

local WATCH = {
    "Inventory_DyeItem", "Inventory_ItemAwarded", "Inventory_FullscreenItemAwarded",
    "Inventory_InventoryChanged", "Profile_CosmeticsDelta", "Inventory_AdminSpawnItem",
    "Battlepass_RedeemedItem", "Battlepass_ItemsUpdated", "Missions_PlayerRewarded",
    "Chests_ChestOpened", "EventSpinner_PrizeReceived", "Events_ClaimReward"
}

log("=== A. server -> client events (read-only, max 4 per remote) ===")
local connected = 0
for _, name in ipairs(WATCH) do
    local r = Remotes:FindFirstChild(name)
    if r and r:IsA("RemoteEvent") then
        local ok = pcall(function()
            local count = 0
            r.OnClientEvent:Connect(function(...)
                count += 1
                if count <= 4 then
                    local args = table.pack(...)
                    local parts = {}
                    for i = 1, math.min(args.n, 8) do
                        table.insert(parts, brief(args[i]))
                    end
                    log("  [IN ] " .. name .. " (" .. args.n .. "args) " .. table.concat(parts, " | "))
                end
            end)
            connected += 1
        end)
        if not ok then log("  !! connect failed: " .. name) end
    end
end
log("  connected to " .. connected .. " remotes (no hooks installed)")

log("=== B. dyed item sample (first 5) ===")
local getC = Remotes:FindFirstChild("Profile_GetCosmetics")
if getC and getC:IsA("RemoteFunction") then
    pcall(function()
        local result = getC:InvokeServer()
        if type(result) ~= "table" then log("  returned " .. type(result)); return end
        local shown = 0
        for _, item in pairs(result) do
            if type(item) == "table" and item.d then
                shown += 1
                if shown <= 5 then
                    log("  item" .. shown .. " = " .. brief(item, 0))
                end
            end
        end
        log("  total items=" .. #result .. " dyed=" .. shown)
    end)
end

log("=== READY — claim 3-5 dyed cosmetics now, then Ctrl+V ===")
