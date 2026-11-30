-- ============================================================
-- 领取物品 抓包工具（只读）
-- 作用：记录点击领取时，客户端发出的请求 + 服务端返回的结果
-- 用法：
--   1) 在游戏里执行本脚本
--   2) 30 秒内去点一次「领取」
--   3) 看到「已复制到剪贴板」后，Ctrl+V 把内容发回来
-- 说明：
--   * 不修改任何远程调用，只打印参数
--   * 不写文件、不联网
--   * 到时间会自动复制，不用手动操作
-- ============================================================

local DURATION       = 30   -- 最长抓取时间（秒）
local FINALIZE_DELAY = 2    -- 检测到奖励事件后再等多久收尾（秒）

local function pack(...)
    return { n = select("#", ...), ... }
end

local lines = {}
local started = os.clock()
local finished = false
local awardSeenAt = nil
local outCount, inCount = 0, 0

local function rgbToHex(d)
    local r, g, b = tonumber(d.r), tonumber(d.g), tonumber(d.b)
    if not (r and g and b) then return nil end
    return string.format("#%02X%02X%02X",
        math.floor(r * 255 + 0.5),
        math.floor(g * 255 + 0.5),
        math.floor(b * 255 + 0.5))
end

local function describe(v, depth)
    depth = depth or 0
    local t = (typeof and typeof(v)) or type(v)
    if t == "string" then
        if #v > 90 then v = v:sub(1, 90) .. "..." end
        return string.format("%q", v)
    elseif t == "number" then
        return string.format("%.6g", v)
    elseif t == "boolean" then
        return tostring(v)
    elseif t == "Vector3" then
        return string.format("V3(%.1f,%.1f,%.1f)", v.X, v.Y, v.Z)
    elseif t == "table" and depth < 3 then
        -- 染色表 {r=,g=,b=} 直接转成 hex，方便一眼看出颜色
        if v.r ~= nil and v.g ~= nil and v.b ~= nil then
            local hex = rgbToHex(v)
            return string.format("d{%.4f,%.4f,%.4f}%s",
                tonumber(v.r) or 0, tonumber(v.g) or 0, tonumber(v.b) or 0,
                hex and ("=" .. hex) or "")
        end
        local out, n = {}, 0
        for k, val in pairs(v) do
            n += 1
            if n > 12 then out[#out+1] = "..." break end
            out[#out+1] = tostring(k) .. "=" .. describe(val, depth + 1)
        end
        return "{" .. table.concat(out, ",") .. "}"
    elseif t == "Instance" then
        return v:GetFullName()
    end
    return "<" .. t .. ">"
end

local function add(dir, name, args)
    if finished then return end
    local parts = {}
    for i = 1, args.n do parts[i] = describe(args[i]) end
    local line = string.format("%s %s | %s", dir, name, table.concat(parts, " | "))
    lines[#lines+1] = line

    if dir == "[OUT]" then outCount += 1 else inCount += 1 end

    -- 看到奖励/删除类事件就开始收尾倒计时
    if not awardSeenAt then
        local lower = string.lower(name)
        if lower:find("award") or lower:find("reward") or lower:find("claim") or lower:find("delta") then
            awardSeenAt = os.clock()
        end
    end
end

-- ---------- 下行：枚举 ReplicatedStorage 里的 RemoteEvent ----------
local hookedIn = 0
do
    local RS = game:GetService("ReplicatedStorage")
    for _, obj in ipairs(RS:GetDescendants()) do
        if obj:IsA("RemoteEvent") then
            local ok = pcall(function()
                obj.OnClientEvent:Connect(function(...)
                    add("[IN ]", obj:GetFullName(), pack(...))
                end)
            end)
            if ok then hookedIn += 1 end
        end
    end
end

-- ---------- 上行：hook __namecall，只记录不拦截 ----------
local hookedOut = false
if type(hookmetamethod) == "function" and type(getnamecallmethod) == "function" then
    local ok = pcall(function()
        local oldNamecall
        oldNamecall = hookmetamethod(game, "__namecall", function(self, ...)
            local method = getnamecallmethod()
            if method == "FireServer" or method == "InvokeServer" then
                if typeof(self) == "Instance" and (self:IsA("RemoteEvent") or self:IsA("RemoteFunction")) then
                    add("[OUT]", self:GetFullName(), pack(...))
                end
            end
            return oldNamecall(self, ...)
        end)
        hookedOut = true
    end)
    if not ok then hookedOut = false end
end

print(("=== 抓包已启动 ===\n监听 %d 个 RemoteEvent（下行），上行 hook: %s\n请在 %d 秒内点击一次领取，结束后会自动复制")
    :format(hookedIn, hookedOut and "已安装" or "不可用", DURATION))

-- ---------- 收尾：复制到剪贴板 ----------
task.spawn(function()
    while os.clock() - started < DURATION do
        if awardSeenAt and os.clock() - awardSeenAt >= FINALIZE_DELAY then break end
        task.wait(0.1)
    end
    finished = true

    local elapsed = os.clock() - started
    local body = #lines > 0 and table.concat(lines, "\n") or "(这次没有抓到任何事件，可能是没点领取，或执行器不支持 hook)"

    local outLines = {}
    for _, l in ipairs(lines) do
        if l:sub(1, 5) == "[OUT]" then outLines[#outLines+1] = l end
    end

    local report = table.concat({
        "=== MoreLife 领取抓包 ===",
        string.format("抓取时长: %.1fs | 上行: %d 条 | 下行: %d 条", elapsed, outCount, inCount),
        "",
        "--- 上行请求（关键：看有没有 Dye/Color/Hex 字段）---",
        #outLines > 0 and table.concat(outLines, "\n") or "(无上行请求)",
        "",
        "--- 全部事件 ---",
        body,
    }, "\n")

    if type(setclipboard) == "function" then
        pcall(setclipboard, report)
        print("=== 已复制到剪贴板，Ctrl+V 发回来即可 ===")
    else
        print("=== 执行器不支持 setclipboard，请手动复制下面的内容 ===")
        print(report)
    end
end)
