local QBCore = exports['qb-core']:GetCoreObject()

-- utils
local function randHex(len)
    local t = {}
    for i=1,len do t[i] = string.format("%x", math.random(0,15)) end
    return table.concat(t)
end


-- Migrations: add soft-delete flags if missing
CreateThread(function()
    MySQL.query.await([[
        ALTER TABLE player_emails
        ADD COLUMN IF NOT EXISTS is_deleted_receiver TINYINT(1) DEFAULT 0,
        ADD COLUMN IF NOT EXISTS is_deleted_sender TINYINT(1) DEFAULT 0
    ]])
end)

local function newSession(citizenid)
    local token = randHex(64)
    local expires = os.date("!%Y-%m-%d %H:%M:%S", os.time() + (60*60*24*7)) -- 7 days
    MySQL.insert.await(
        'INSERT INTO email_sessions (citizenid, session_token, expires_at) VALUES (?, ?, ?)',
        { citizenid, token, expires }
    )
    return token, expires
end

-- Register (explicit)
RegisterNetEvent("qb-email:register", function(data)
    local src = source
    local xPlayer = QBCore.Functions.GetPlayer(src); 
    if not xPlayer then 
        print("^1[qb-email] register: no player for src^0", src)
        return TriggerClientEvent("qb-email:notify", src, "No player found")
    end

    local citizenid = xPlayer.PlayerData.citizenid
    local address = tostring(data.address or ""):lower()
    local password = tostring(data.password or "")

    if #address < 3 or not string.find(address, "@") then
        return TriggerClientEvent("qb-email:notify", src, "Enter a valid address e.g. name@citymail")
    end
    if #password < 3 then
        return TriggerClientEvent("qb-email:notify", src, "Password too short")
    end

    local existed = MySQL.single.await(
        'SELECT id FROM email_accounts WHERE citizenid = ? OR address = ?',
        { citizenid, address }
    )
    if existed then
        return TriggerClientEvent("qb-email:notify", src, "Account already exists")
    end

    local salt = randHex(16)
    -- Hash is computed by MySQL: SHA2(CONCAT(salt, password), 256)
    local okAcc = MySQL.insert.await(
        'INSERT INTO email_accounts (citizenid, address, password_hash, salt) VALUES (?, ?, SHA2(CONCAT(?, ?), 256), ?)',
        { citizenid, address, salt, password, salt }
    )
    if not okAcc then
        print("^1[qb-email] register: failed to insert account^0", citizenid, address)
        return TriggerClientEvent("qb-email:notify", src, "Register failed (DB)")
    end

    -- default prefs
    MySQL.insert.await(
        'INSERT IGNORE INTO email_preferences (citizenid, accent, notify, signature, display_name) VALUES (?, ?, ?, ?, ?)',
        { citizenid, '#4f46e5', 1, "Regards,\\n"..(xPlayer.PlayerData.charinfo.firstname or 'User'),
          xPlayer.PlayerData.charinfo.firstname .. ' ' .. xPlayer.PlayerData.charinfo.lastname }
    )

    local token = newSession(citizenid)
    TriggerClientEvent("qb-email:login-ok", src, { address = address, token = token })
    TriggerClientEvent("qb-email:notify", src, "Account created", "success")
    print(("^2[qb-email] registered %s (%s)^0"):format(address, citizenid))
end)

-- Login (uses SQL to validate password: SHA2(CONCAT(salt, ?), 256))
QBCore.Functions.CreateCallback("qb-email:login", function(src, cb, data)
    local xPlayer = QBCore.Functions.GetPlayer(src); 
    if not xPlayer then 
        print("^1[qb-email] login: no player for src^0", src)
        return cb(false, "No player")
    end

    local citizenid = xPlayer.PlayerData.citizenid
    local address = tostring(data.address or ""):lower()
    local password = tostring(data.password or "")

    if #address < 3 or not string.find(address, "@") then
        return cb(false, "Enter a valid address e.g. yourname@citymail")
    end
    if #password < 1 then
        return cb(false, "Enter your password")
    end

    local row = MySQL.single.await('SELECT * FROM email_accounts WHERE address = ?', { address })

    -- OPTIONAL: auto-create account if not found
    local AUTO_CREATE_IF_MISSING = true
    if not row and AUTO_CREATE_IF_MISSING then
        local salt = randHex(16)
        local ok = MySQL.insert.await(
            'INSERT INTO email_accounts (citizenid, address, password_hash, salt) VALUES (?, ?, SHA2(CONCAT(?, ?), 256), ?)',
            { citizenid, address, salt, password, salt }
        )
        if not ok then
            print("^1[qb-email] login autocreate failed^0", citizenid, address)
            return cb(false, "DB error creating account")
        end
        -- default prefs
        MySQL.insert.await(
            'INSERT IGNORE INTO email_preferences (citizenid, accent, notify, signature, display_name) VALUES (?, ?, ?, ?, ?)',
            { citizenid, '#4f46e5', 1, "Regards,\\n"..(xPlayer.PlayerData.charinfo.firstname or 'User'),
              xPlayer.PlayerData.charinfo.firstname .. ' ' .. xPlayer.PlayerData.charinfo.lastname }
        )
        row = MySQL.single.await('SELECT * FROM email_accounts WHERE address = ?', { address })
        print(("^3[qb-email] autocreated account for %s (%s)^0"):format(address, citizenid))
    end

    if not row then 
        return cb(false, "Account not found. Use Register.")
    end

    if row.citizenid ~= citizenid then
        return cb(false, "That address belongs to another character")
    end

    -- Validate password by SQL comparison
    local valid = MySQL.single.await('SELECT id FROM email_accounts WHERE address = ? AND password_hash = SHA2(CONCAT(salt, ?), 256)', { address, password })
    if not valid then
        return cb(false, "Wrong password")
    end

    local token = newSession(citizenid)
    cb(true, { address = row.address, token = token })
    print(("^2[qb-email] login ok %s (%s)^0"):format(row.address, citizenid))
end)

-- Session check
QBCore.Functions.CreateCallback("qb-email:session", function(src, cb, token)
    local xPlayer = QBCore.Functions.GetPlayer(src); if not xPlayer then return cb(false) end
    local citizenid = xPlayer.PlayerData.citizenid
    if not token or token == "" then return cb(false) end
    local row = MySQL.single.await(
        'SELECT s.*, a.address FROM email_sessions s JOIN email_accounts a ON a.citizenid=s.citizenid WHERE s.session_token = ? AND s.citizenid = ? AND s.expires_at > NOW()',
        {token, citizenid}
    )
    if row then cb(true, { address = row.address }) else cb(false) end
end)

-- Preferences
QBCore.Functions.CreateCallback("qb-email:getPrefs", function(src, cb)
    local xPlayer = QBCore.Functions.GetPlayer(src); if not xPlayer then return cb({}) end
    local cid = xPlayer.PlayerData.citizenid
    local row = MySQL.single.await('SELECT accent, notify, signature, display_name FROM email_preferences WHERE citizenid = ?', { cid }) or {}
    cb(row)
end)

RegisterNetEvent("qb-email:savePrefs", function(prefs)
    local src = source
    local xPlayer = QBCore.Functions.GetPlayer(src); if not xPlayer then return end
    local cid = xPlayer.PlayerData.citizenid
    MySQL.update.await('UPDATE email_preferences SET accent=?, notify=?, signature=?, display_name=? WHERE citizenid=?',
        { prefs.accent or '#4f46e5', prefs.notify and 1 or 0, prefs.signature or '', prefs.display_name or '', cid })
    TriggerClientEvent("qb-email:notify", src, "Preferences saved", "success")
end)

RegisterNetEvent("qb-email:addLabel", function(name)
    local src = source
    local xPlayer = QBCore.Functions.GetPlayer(src); if not xPlayer then return end
    if not name or name == "" then return end
    local cid = xPlayer.PlayerData.citizenid
    MySQL.insert.await('INSERT INTO email_labels (citizenid, name) VALUES (?, ?)', { cid, name })
    TriggerClientEvent("qb-email:notify", src, "Label added", "success")
end)

RegisterNetEvent("qb-email:addFilter", function(data)
    local src = source
    local xPlayer = QBCore.Functions.GetPlayer(src); if not xPlayer then return end
    local cid = xPlayer.PlayerData.citizenid
    local match_text = tostring(data.match or '')
    local action_text = tostring(data.action or '')
    if #match_text < 3 or #action_text < 3 then
        return TriggerClientEvent("qb-email:notify", src, "Invalid filter")
    end
    MySQL.insert.await('INSERT INTO email_filters (citizenid, match_text, action_text) VALUES (?, ?, ?)', { cid, match_text, action_text })
    TriggerClientEvent("qb-email:notify", src, "Filter added", "success")
end)

-- Emails
QBCore.Functions.CreateCallback("qb-email:getEmails", function(source, cb)
    local xPlayer = QBCore.Functions.GetPlayer(source); if not xPlayer then return cb({}) end
    local cid = xPlayer.PlayerData.citizenid
    local result = MySQL.query.await([[SELECT e.id, e.sender_identifier, e.receiver_identifier,
            af.address AS sender_address, at.address AS receiver_address,
            e.subject, e.message, e.timestamp, e.is_read
        FROM player_emails e
        LEFT JOIN email_accounts af ON af.citizenid = e.sender_identifier
        LEFT JOIN email_accounts at ON at.citizenid = e.receiver_identifier
        WHERE e.receiver_identifier = ? AND (e.is_deleted_receiver = 0 OR e.is_deleted_receiver IS NULL)
        ORDER BY e.timestamp DESC]], { cid }) or {}
    cb(result)
end)

RegisterNetEvent("qb-email:sendEmail", function(data)
    local src = source
    local sender = QBCore.Functions.GetPlayer(src); if not sender then return end
    local subject = tostring(data.subject or ""):sub(1,255)
    local message = tostring(data.message or "")
    local toAddress = tostring(data.to or ""):lower()

    local receiverAcc = MySQL.single.await('SELECT citizenid FROM email_accounts WHERE address = ?', { toAddress })
    if not receiverAcc then
        return TriggerClientEvent("qb-email:notify", src, "Recipient not found")
    end

    MySQL.insert.await('INSERT INTO player_emails (sender_identifier, receiver_identifier, subject, message) VALUES (?, ?, ?, ?)', {
        sender.PlayerData.citizenid, receiverAcc.citizenid, subject, message
    })

    local target = QBCore.Functions.GetPlayerByCitizenId(receiverAcc.citizenid)
    if target then
        TriggerClientEvent("qb-email:newEmail", target.PlayerData.source, {
            id = 0,
            sender = sender.PlayerData.charinfo.firstname .. " " .. sender.PlayerData.charinfo.lastname,
            subject = subject,
            message = message,
            date = os.date("%d/%m/%Y %I:%M %p")
        })
        TriggerClientEvent("QBCore:Notify", target.PlayerData.source, "New email received", "success")
    end

    TriggerClientEvent("qb-email:notify", src, "Email sent", "success")
end)


-- Sent mailbox
QBCore.Functions.CreateCallback("qb-email:getSentEmails", function(source, cb)
    local xPlayer = QBCore.Functions.GetPlayer(source); if not xPlayer then return cb({}) end
    local cid = xPlayer.PlayerData.citizenid
    local result = MySQL.query.await([[SELECT e.id, e.sender_identifier, e.receiver_identifier,
                af.address AS sender_address, at.address AS receiver_address,
                e.subject, e.message, e.timestamp, e.is_read
            FROM player_emails e
            LEFT JOIN email_accounts af ON af.citizenid = e.sender_identifier
            LEFT JOIN email_accounts at ON at.citizenid = e.receiver_identifier
            WHERE e.sender_identifier = ?
            ORDER BY e.timestamp DESC]], { cid }) or {}
    cb(result)
end)


-- Drafts: list
QBCore.Functions.CreateCallback("qb-email:getDrafts", function(source, cb)
    local xPlayer = QBCore.Functions.GetPlayer(source); if not xPlayer then return cb({}) end
    local cid = xPlayer.PlayerData.citizenid
    local result = MySQL.query.await([[
        CREATE TABLE IF NOT EXISTS email_drafts (
            id INT AUTO_INCREMENT PRIMARY KEY,
            sender_identifier VARCHAR(50) NOT NULL,
            to_address VARCHAR(120) DEFAULT NULL,
            subject VARCHAR(255) DEFAULT NULL,
            body LONGTEXT DEFAULT NULL,
            updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP
        )
    ]]) -- ensure table exists (MySQL allows DDL here)
    local drafts = MySQL.query.await([[SELECT id, sender_identifier, to_address, subject, body, updated_at FROM email_drafts WHERE sender_identifier = ? ORDER BY updated_at DESC]], { cid }) or {}
    cb(drafts)
end)

-- Draft by id
QBCore.Functions.CreateCallback("qb-email:getDraftById", function(source, cb, draftId)
    local xPlayer = QBCore.Functions.GetPlayer(source); if not xPlayer then return cb(nil) end
    local cid = xPlayer.PlayerData.citizenid
    local row = MySQL.single.await('SELECT id, sender_identifier, to_address, subject, body FROM email_drafts WHERE id = ? AND sender_identifier = ?', { tonumber(draftId or 0) or 0, cid })
    cb(row)
end)

-- Save draft (insert or update)
RegisterNetEvent("qb-email:saveDraft", function(data)
    local src = source
    local xPlayer = QBCore.Functions.GetPlayer(src); if not xPlayer then return end
    local cid = xPlayer.PlayerData.citizenid
    local id = tonumber(data.id or 0) or 0
    local to_address = tostring(data.to or '')
    local subject = tostring(data.subject or '')
    local body = tostring(data.body or '')

    MySQL.query.await([[
        CREATE TABLE IF NOT EXISTS email_drafts (
            id INT AUTO_INCREMENT PRIMARY KEY,
            sender_identifier VARCHAR(50) NOT NULL,
            to_address VARCHAR(120) DEFAULT NULL,
            subject VARCHAR(255) DEFAULT NULL,
            body LONGTEXT DEFAULT NULL,
            updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP
        )
    ]])

    if id > 0 then
        MySQL.update.await('UPDATE email_drafts SET to_address=?, subject=?, body=? WHERE id=? AND sender_identifier=?', { to_address, subject, body, id, cid })
    else
        MySQL.insert.await('INSERT INTO email_drafts (sender_identifier, to_address, subject, body) VALUES (?, ?, ?, ?)', { cid, to_address, subject, body })
    end
    TriggerClientEvent("qb-email:notify", src, "Draft saved", "success")
    TriggerClientEvent("qb-email:newEmail", src, {}) -- noop refresh
    TriggerClientEvent("qb-email:login-ok", src, {}) -- noop refresh
    -- simple notify back to NUI to refresh drafts
    TriggerClientEvent("__cfx_nui:qb-email", src, json.encode({ action = "draftSaved" }))
    -- if above event channel isn't available, we also push via SendNUIMessage by echoing to JS: use a dedicated event
    TriggerClientEvent("qb-email:draftSaved", src)
end)

-- Fallback event to NUI for draftSaved
RegisterNetEvent("qb-email:draftSaved", function()
    local src = source
    TriggerClientEvent("qb-email:notify", src, "Draft saved", "success")
    -- NUI will listen for this via window message relay (client already wired)
    SendNUIMessage({ action = "draftSaved" })
end)


RegisterNetEvent("qb-email:deleteEmail", function(data)
    local src = source
    local xPlayer = QBCore.Functions.GetPlayer(src); if not xPlayer then return end
    local cid = xPlayer.PlayerData.citizenid
    local id = tonumber(data and data.id or 0) or 0
    local box = tostring(data and data.box or 'inbox')
    if id <= 0 then return end
    if box == 'sent' then
        MySQL.update.await('UPDATE player_emails SET is_deleted_sender = 1 WHERE id = ? AND sender_identifier = ?', { id, cid })
    else
        MySQL.update.await('UPDATE player_emails SET is_deleted_receiver = 1 WHERE id = ? AND receiver_identifier = ?', { id, cid })
    end
    TriggerClientEvent("qb-email:notify", src, "Deleted", "error")
end)


-- Deleted (Trash) view
QBCore.Functions.CreateCallback("qb-email:getTrash", function(source, cb)
    local xPlayer = QBCore.Functions.GetPlayer(source); if not xPlayer then return cb({}) end
    local cid = xPlayer.PlayerData.citizenid
    local result = MySQL.query.await([[
        SELECT e.id, e.sender_identifier, e.receiver_identifier,
               af.address AS sender_address, at.address AS receiver_address,
               e.subject, e.message, e.timestamp, e.is_read,
               e.is_deleted_receiver, e.is_deleted_sender
        FROM player_emails e
        LEFT JOIN email_accounts af ON af.citizenid = e.sender_identifier
        LEFT JOIN email_accounts at ON at.citizenid = e.receiver_identifier
        WHERE (e.receiver_identifier = ? AND e.is_deleted_receiver = 1)
           OR (e.sender_identifier = ? AND e.is_deleted_sender = 1)
        ORDER BY e.timestamp DESC
    ]], { cid, cid }) or {}
    cb(result)
end)


RegisterNetEvent("qb-email:restoreEmail", function(data)
    local src = source
    local xPlayer = QBCore.Functions.GetPlayer(src); if not xPlayer then return end
    local cid = xPlayer.PlayerData.citizenid
    local id = tonumber(data and data.id or 0) or 0
    if id <= 0 then return end
    local row = MySQL.single.await('SELECT sender_identifier, receiver_identifier FROM player_emails WHERE id = ?', { id })
    if not row then return end
    if row.receiver_identifier == cid then
        MySQL.update.await('UPDATE player_emails SET is_deleted_receiver = 0 WHERE id = ?', { id })
    elseif row.sender_identifier == cid then
        MySQL.update.await('UPDATE player_emails SET is_deleted_sender = 0 WHERE id = ?', { id })
    end
    TriggerClientEvent("qb-email:notify", src, "Restored", "success")
end)


RegisterNetEvent("qb-email:logout", function()
    local src = source
    local xPlayer = QBCore.Functions.GetPlayer(src); if not xPlayer then return end
    local cid = xPlayer.PlayerData.citizenid
    MySQL.update.await("DELETE FROM email_sessions WHERE citizenid = ?", { cid })
    TriggerClientEvent("qb-email:notify", src, "Logged out", "primary")
end)
