local JF = JobForge

local NO_JOB = "That job doesn't exist any more."
local NOT_YOURS = "That isn't your job."
local function quoted(job) return "\"" .. job.spec.name .. "\"" end

function JF.SellJob(ply, id, price)
    if not JF.Get("market_on") then return false, "The marketplace is closed." end
    local job = JF.Jobs[id]
    if not job then return false, NO_JOB end
    if job.owner ~= ply:SteamID64() then return false, NOT_YOURS end
    if job.status ~= "active" or job.expired then return false, "Only active jobs can be sold." end
    if job.issues then return false, "Change this job to fit the server's limits first." end

    local fixed, low, high, currency = JF.SalePrice(job)
    if fixed then
        price = fixed
        if price <= 0 then return false, "This job was free, so it can't be sold." end
    else
        price = tonumber(price)
        if not price or price ~= price then return false, "Enter a price." end
        price = math.floor(price)
        if price < low or price > high then
            return false, "The price must be between " .. JF.Format(low, currency) .. " and " .. JF.Format(high, currency) .. "."
        end
    end

    job.sale = {price = price, currency = currency, since = os.time()}
    job.off = nil
    JF.CancelInvites(id)
    for _, other in ipairs(player.GetAll()) do
        if other ~= ply and JF.IsMember(job, other:SteamID64()) then
            JF.Notify(other, false, quoted(job) .. " is for sale, so you can't use it for now.")
        end
    end
    JF.PublishJob(job)
    JF.Log("market", ply, "put " .. quoted(job) .. " up for sale for " .. JF.Format(price, currency))
    return true, quoted(job) .. " is for sale for " .. JF.Format(price, currency) .. "."
end

function JF.UnsellJob(ply, id)
    local job = JF.Jobs[id]
    if not job then return false, NO_JOB end
    if job.owner ~= ply:SteamID64() then return false, NOT_YOURS end
    if not job.sale then return false, "That job isn't for sale." end
    job.sale = nil
    JF.PublishJob(job)
    JF.Log("market", ply, "took " .. quoted(job) .. " off the marketplace")
    return true, quoted(job) .. " isn't for sale any more."
end

function JF.BuyJob(ply, id, expected)
    if not JF.Get("market_on") then return false, "The marketplace is closed." end
    local job = JF.Jobs[id]
    if not job or not job.sale then return false, "That job isn't for sale any more." end
    local sid, price, currency = ply:SteamID64(), job.sale.price, job.sale.currency
    if job.owner == sid then return false, "That's already your job." end
    if expected ~= price then return false, "The price has changed. Have another look." end
    if not JF.CanBuy(ply) then return false, "You can't buy custom jobs on this server right now." end
    if JF.CountOwned(sid) >= JF.Limit(ply, "max_jobs") then
        return false, "You already own the maximum of " .. JF.Limit(ply, "max_jobs") .. " jobs."
    end

    local spec = table.Copy(job.spec)
    spec.members = {}
    local issues = JF.FindIssues({spec = spec, owner = sid})
    if #issues > 0 then return false, "That job is over your limits. " .. issues[1] end

    local paid, why = JF.Charge(ply, price, currency)
    if not paid then return false, why end

    local seller, sellerName, oldMembers = job.owner, job.ownerName, job.spec.members
    job.sale, job.off, job.exempt, job.issues, job.issueSince = nil, nil, nil, nil, nil
    job.owner, job.ownerName = sid, ply:Nick()
    job.ownerRank, job.ownerSuper = string.lower(ply:GetUserGroup()), ply:IsSuperAdmin() or nil
    job.spec = spec
    job.boughtFor, job.boughtIn = price, currency
    job.pastOwners = job.pastOwners or {}
    table.insert(job.pastOwners, seller)
    local before = table.HasValue(job.pastOwners, sid)
    job.freeFriends = JF.Get("market_free_friend") and not before and 1 or nil
    job.worth = (JF.Price(spec))
    JF.PublishJob(job)
    JF.Payout(seller, price, currency, quoted(job) .. " was sold to " .. ply:Nick() .. " for " .. JF.Format(price, currency) .. ".")

    JF.RefundFriends(job, oldMembers)
    for _, m in ipairs(oldMembers) do
        local friend = player.GetBySteamID64(m.sid)
        if IsValid(friend) and friend ~= ply then JF.Notify(friend, false, quoted(job) .. " was sold, so it isn't shared with you any more.") end
    end
    JF.Log("market", ply, "bought " .. quoted(job) .. " from " .. sellerName .. " for " .. JF.Format(price, currency))
    return true, quoted(job) .. " is yours now." .. (job.freeFriends and " You can add 1 friend for free." or "")
end

function JF.CheckSale(job)
    if not job.sale then return end
    if JF.Get("market_on") and job.status == "active" and not job.expired and not job.issues then return end
    job.sale = nil
    local owner = player.GetBySteamID64(job.owner)
    if IsValid(owner) then JF.Notify(owner, false, quoted(job) .. " was taken off the marketplace.") end
end

function JF.CheckSales()
    for _, job in pairs(JF.Jobs) do
        if job.sale then
            JF.CheckSale(job)
            if not job.sale then JF.PublishJob(job) end
        end
    end
end

function JF.Payout(sid, amount, currency, text)
    if amount <= 0 then return end
    local ply = player.GetBySteamID64(sid)
    if IsValid(ply) and JF.GetBalance(ply, currency) and JF.Pay(ply, currency, amount) then
        JF.Notify(ply, true, text)
        JF.SendBalances(ply)
        return
    end
    JF.SavePayout(sid, amount, currency, text)
end

function JF.CollectPayouts(ply)
    if ply.JobForgeCollecting then return end
    ply.JobForgeCollecting = true
    JF.TakePayouts(ply:SteamID64(), function(rows)
        ply.JobForgeCollecting = nil
        for _, row in ipairs(rows) do
            local amount, text = tonumber(row.amount), row.text
            if JF.Currencies[row.currency] then JF.Payout(row.sid, amount, row.currency, text) else JF.SavePayout(row.sid, amount, row.currency, text) end
        end
    end)
end

local invites = {}
local INVITE_TIME = 600

local function withFriend(job, sid, name)
    local spec = table.Copy(job.spec)
    table.insert(spec.members, {sid = sid, name = name})
    return spec
end

function JF.RefundFriends(job, removed)
    for _, m in ipairs(removed) do
        local amount = math.floor((m.paid or 0) * JF.Get("friend_refund") / 100)
        if amount > 0 then
            JF.Payout(m.sid, amount, job.currency, "You got " .. JF.Format(amount, job.currency) .. " back for " .. quoted(job) .. ".")
            JF.Log("edited", nil, "gave " .. m.name .. " " .. JF.Format(amount, job.currency) .. " back for " .. quoted(job))
        end
    end
end

function JF.CancelInvites(id)
    for sid in pairs(invites[id] or {}) do
        local ply = player.GetBySteamID64(sid)
        if IsValid(ply) then JF.Send(ply, "uninvite", {id = id}) end
    end
    invites[id] = nil
end

function JF.HasInvite(ply)
    for _, list in pairs(invites) do
        local invite = list[ply:SteamID64()]
        if invite and invite.ends > CurTime() then return true end
    end
    return false
end

local function canJoin(job, ownerLimit)
    if job.status ~= "active" or job.expired then return false, "That job isn't active." end
    if job.sale then return false, "That job is for sale." end
    if #job.spec.members >= ownerLimit then return false, "That job already has as many friends as it can." end
    return true
end

function JF.InviteFriend(ply, id, sid)
    if not JF.Get("friend_pays") then return false, "Friends can't pay for themselves on this server." end
    local job = JF.Jobs[id]
    if not job then return false, NO_JOB end
    if job.owner ~= ply:SteamID64() then return false, NOT_YOURS end
    local friend = JF.IsSteamID64(sid) and player.GetBySteamID64(sid)
    if not IsValid(friend) then return false, "They have to be online to accept." end
    if JF.IsMember(job, sid) then return false, "They can already use this job." end
    local limit = JF.Limit(ply, "max_members")
    local ok, why = canJoin(job, limit)
    if not ok then return false, why end

    local old = invites[id] and invites[id][sid]
    if old and old.ends > CurTime() then return false, "They already have an invite." end
    friend.JobForgeDeclined = friend.JobForgeDeclined or {}
    if (friend.JobForgeDeclined[ply:SteamID64()] or 0) > CurTime() then return false, "They turned you down. Wait a few minutes before asking again." end

    local spec = withFriend(job, sid, friend:Nick())
    local price = JF.EditCost(job, spec, ply)
    invites[id] = invites[id] or {}
    invites[id][sid] = {price = price, limit = limit, ends = CurTime() + INVITE_TIME}
    JF.Send(friend, "invite", {id = id, name = job.spec.name, color = job.spec.color, owner = job.ownerName, price = price, currency = job.currency, time = INVITE_TIME})
    JF.Notify(friend, true, job.ownerName .. " invited you to share " .. quoted(job) .. " for " .. JF.Format(price, job.currency) .. ". Type " .. JF.Get("chat_command") .. " to answer.")
    return true, "Invite sent to " .. friend:Nick() .. "."
end

function JF.AnswerInvite(ply, id, accept)
    local sid = ply:SteamID64()
    local invite = invites[id] and invites[id][sid]
    if invite then invites[id][sid] = nil end
    local job = JF.Jobs[id]
    if not invite or invite.ends < CurTime() or not job then return false, "That invite has run out. Ask for a new one." end
    local owner = player.GetBySteamID64(job.owner)

    if accept ~= true then
        ply.JobForgeDeclined = ply.JobForgeDeclined or {}
        ply.JobForgeDeclined[job.owner] = CurTime() + 300
        if IsValid(owner) then JF.Notify(owner, false, ply:Nick() .. " turned down your invite to " .. quoted(job) .. ".") end
        return true, "Invite turned down."
    end
    if JF.IsMember(job, sid) then return false, "You can already use this job." end
    local ok, why = canJoin(job, invite.limit)
    if not ok then return false, why end

    local spec = withFriend(job, sid, ply:Nick())
    local share = math.max(0, (JF.Price(spec, job.freeFriends)) - (JF.Price(job.spec, job.freeFriends)))
    local paid, problem = JF.Charge(ply, invite.price, job.currency)
    if not paid then return false, problem end

    spec.members[#spec.members].share = share
    spec.members[#spec.members].paid = invite.price
    job.worth = math.max(job.worth or 0, (JF.Price(job.spec, job.freeFriends))) + share
    job.spec = spec
    JF.UpdateIssues(job)
    JF.PublishJob(job)
    JF.Log("edited", ply, "joined the job " .. quoted(job) .. " owned by " .. job.ownerName .. ", paid " .. JF.Format(invite.price, job.currency))
    if IsValid(owner) then JF.Notify(owner, true, ply:Nick() .. " joined " .. quoted(job) .. ".") end
    return true, "You can use " .. quoted(job) .. " now."
end
