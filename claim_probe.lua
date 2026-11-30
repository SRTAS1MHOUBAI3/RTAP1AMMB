-- claim_probe.lua — 综合探测：领取带 dye 物品时的数据流
-- 用法：执行后 60 秒内，领取 3-5 个带 Dye Color 标注的饰品/装扮/坐骑
-- 只读：不主动调用任何 Remote，不修改游戏状态
-- 60 秒后自动解除 hook，输出写入剪贴板

local REPORT = {}
local function log(s)
    local line = tostring(s)
    table.insert(REPORT, line)
    print("[claim] " .. line)
end

local function dump(v, depth)
    depth = depth or 0
    if depth > 3 then return "..." end
    local tv = type(v)
    if tv == "nil" then return "nil" end
    if tv == "number" or tv == "string" or tv == "boolean" then
        return tv .. "(" .. tostring(v) .. ")"
    end
    if tv == "Color3" then
        local ok, hex = pcall(function() return v:ToHex() end)
        return "Color3(#" .. tostring(ok and hex or v) .. ")"
    end
    if tv == "Instance" then
        local ok, full = pcall(function() return v:GetFullName() end)
        return "Instance(" .. tostring(ok and full or v.Name) .. ")"
    end
    if tv == "table" then
        local parts = {}
        local count = 0
        for k, val in pairs(v) do
            count += 1
            if count > 40 then table.insert(parts, "...truncated"); break end
            table.insert(parts, tostring(k) .. "=" .. dump(val, depth + 1))
        end
        return "table{" .. table.concat(parts, ", ") .. "}"
    end
    return tv
end

local RS = game:GetService("ReplicatedStorage")
local Remotes = RS:WaitForChild("Remotes", 5)
if not Remotes then
    log("!! Remotes not found")
    return
end

local WATCH = {
    "Inventory_DyeItem", "Inventory_ItemAwarded", "Inventory_FullscreenItemAwarded",
    "Inventory_InventoryChanged", "Profile_CosmeticsDelta", "Inventory_AdminSpawnItem",
    "Battlepass_RedeemItem", "Battlepass_RedeemedItem", "Missions_GetMissionPrize",
    "Missions_PlayerRewarded", "Chests_OpenChest", "Chests_ChestOpened",
    "Pets_Hatch", "Events_ClaimReward", "EventSpinner_PrizeReceived"
}

log("=== A. watch OnClientEvent (server -> client) ===")
for _, name in ipairs(WATCH) do
    local r = Remotes:FindFirstChild(name)
    if r and r:IsA("RemoteEvent") then
        local ok = pcall(function()
            r.OnClientEvent:Connect(function(...)
                log("  [IN ] " .. name .. " args=" .. dump(table.pack(...)))
            end)
        end)
        if ok then log("  connected: " .. name) end
    end
end

log("=== B. watch FireServer (client -> server) ===")
local hookfn = hookfunc or hookfunction
local newc = newcclosure or function(f) return f end
local restore = restorefunc or restorefunction

if not hookfn then
    log("  !! hookfunction unavailable")
else
    local watchSet = {}
    for _, name in ipairs(WATCH) do watchSet[name] = true end
    local originalFire = hookfn(RemoteEvent.FireServer, newc(function(self, ...)
        local name = ""
        pcall(function() name = self.Name end)
        if watchSet[name] then
            log("  [OUT] " .. name .. " args=" .. dump(table.pack(...)))
        end
        return originalFire(self, ...)
    end))
    task.delay(60, function()
        if restore then pcall(restore, originalFire) end
        log("  FireServer hook removed")
    end)
end

log("=== C. sample dyed items from Profile_GetCosmetics ===")
local getCosmetics = Remotes:FindFirstChild("Profile_GetCosmetics")
if getCosmetics and getCosmetics:IsA("RemoteFunction") then
    pcall(function()
        local result = getCosmetics:InvokeServer()
        if type(result) ~= "table" then
            log("  returned " .. type(result))
            return
        end
        log("  total items: " .. #result)
        local shown = 0
        for _, item in pairs(result) do
            if type(item) == "table" and item.d then
                shown += 1
                if shown <= 5 then
                    log("  --- dyed item #" .. shown .. " ---")
                    for k, v in pairs(item) do
                        log("    " .. tostring(k) .. " = " .. dump(v))
                    end
                end
            end
        end
        log("  dyed items found: " .. shown)
    end)
end

log("=== READY — claim 3-5 dyed cosmetics now (60s) ===")
task.delay(62, function()
    if setclipboard then pcall(setclipboard, table.concat(REPORT, "\n")) end
    log("=== done — paste console output back ===")
end)
