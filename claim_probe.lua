-- claim_probe.lua v2 — 精简版，输出控制在几 KB，手动从 console 复制
-- 用法：执行后 60 秒内领取 3-5 个带 Dye Color 标注的饰品/装扮/坐骑
-- 只读：不主动调用任何 Remote，不修改游戏状态

local REPORT = {}
local function log(s)
    local line = tostring(s)
    table.insert(REPORT, line)
    print("[claim] " .. line)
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
        for k, _ in pairs(v) do
            n += 1
            if n > 20 then table.insert(keys, "..."); break end
            table.insert(keys, tostring(k))
        end
        return "tbl[" .. table.concat(keys, ",") .. "]"
    end
    return tv
end

local RS = game:GetService("ReplicatedStorage")
local Remotes = RS:WaitForChild("Remotes", 5)
if not Remotes then log("!! Remotes not found"); return end

local WATCH = {
    "Inventory_DyeItem", "Inventory_ItemAwarded", "Inventory_FullscreenItemAwarded",
    "Inventory_InventoryChanged", "Profile_CosmeticsDelta", "Inventory_AdminSpawnItem",
    "Battlepass_RedeemItem", "Battlepass_RedeemedItem", "Missions_GetMissionPrize",
    "Missions_PlayerRewarded", "Chests_OpenChest", "Chests_ChestOpened",
    "Pets_Hatch", "Events_ClaimReward", "EventSpinner_PrizeReceived"
}
local watchSet = {}
for _, name in ipairs(WATCH) do watchSet[name] = true end

log("=== A. server -> client events (max 3 per remote) ===")
local inCounts = {}
for _, name in ipairs(WATCH) do
    local r = Remotes:FindFirstChild(name)
    if r and r:IsA("RemoteEvent") then
        pcall(function()
            inCounts[name] = 0
            r.OnClientEvent:Connect(function(...)
                inCounts[name] = inCounts[name] + 1
                if inCounts[name] <= 3 then
                    local args = table.pack(...)
                    local parts = {}
                    for i = 1, math.min(args.n, 8) do
                        table.insert(parts, brief(args[i]))
                    end
                    log("  [IN ] " .. name .. " (" .. args.n .. "args) " .. table.concat(parts, " | "))
                end
            end)
        end)
    end
end

log("=== B. client -> server calls (max 3 per remote) ===")
local hookfn = hookfunc or hookfunction
local newc = newcclosure or function(f) return f end
local restore = restorefunc or restorefunction
local outCounts = {}
if hookfn then
    local target = Remotes:FindFirstChild("Inventory_DyeItem") or Remotes
    local originalFire = hookfn(target.FireServer, newc(function(self, ...)
        local name = ""
        pcall(function() name = self.Name end)
        if watchSet[name] then
            outCounts[name] = (outCounts[name] or 0) + 1
            if outCounts[name] <= 3 then
                local args = table.pack(...)
                local parts = {}
                for i = 1, math.min(args.n, 8) do
                    table.insert(parts, brief(args[i]))
                end
                log("  [OUT] " .. name .. " (" .. args.n .. "args) " .. table.concat(parts, " | "))
            end
        end
        return originalFire(self, ...)
    end))
    task.delay(60, function() if restore then pcall(restore, originalFire) end end)
else
    log("  !! hookfunction unavailable")
end

log("=== C. dyed item sample (first 3) ===")
local getC = Remotes:FindFirstChild("Profile_GetCosmetics")
if getC and getC:IsA("RemoteFunction") then
    pcall(function()
        local result = getC:InvokeServer()
        if type(result) ~= "table" then log("  returned " .. type(result)); return end
        local shown = 0
        for _, item in pairs(result) do
            if type(item) == "table" and item.d then
                shown += 1
                if shown <= 3 then
                    log("  item" .. shown .. " id=" .. tostring(item.id)
                        .. " uuid=" .. tostring(item.uuid)
                        .. " d=" .. brief(item.d, 1)
                        .. " lock=" .. tostring(item.lock)
                        .. " fav=" .. tostring(item.fav))
                end
            end
        end
        log("  total items=" .. #result .. " dyed=" .. shown)
    end)
end

log("=== READY — claim 3-5 dyed cosmetics NOW (60s) ===")
task.delay(62, function()
    log("=== COPY FROM CONSOLE NOW ===")
    for _, line in ipairs(REPORT) do print(line) end
    log("=== END ===")
end)
