local QBCore = exports['qb-core']:GetCoreObject()

local sessionTokenKey = "qb_email_session"
local sessionToken = GetResourceKvpString(sessionTokenKey)

-- Ensure UI hidden on resource start / player join
AddEventHandler('onClientResourceStart', function(resName)
    if resName == GetCurrentResourceName() then
        SetNuiFocus(false, false)
        SendNUIMessage({ action = 'hardHide' })
        SendNUIMessage({ action = 'closeCompose' })
    end
end)

-- Extra guards: also hide when player loads or spawns
RegisterNetEvent('QBCore:Client:OnPlayerLoaded', function()
    SetNuiFocus(false, false)
    SendNUIMessage({ action = 'hardHide' })
    SendNUIMessage({ action = 'closeCompose' })
end)

AddEventHandler('playerSpawned', function()
    SetNuiFocus(false, false)
    SendNUIMessage({ action = 'hardHide' })
    SendNUIMessage({ action = 'closeCompose' })
end)

-- Command to open email panel
RegisterCommand("email", function()
    SetNuiFocus(true, true)
    SendNUIMessage({ action = "open" })
    -- Validate session
    QBCore.Functions.TriggerCallback("qb-email:session", function(ok, payload)
        SendNUIMessage({ action = "sessionResult", ok = ok, address = payload and payload.address or nil })
    end, sessionToken)
    -- Load preferences
    QBCore.Functions.TriggerCallback("qb-email:getPrefs", function(prefs)
        SendNUIMessage({ action = "prefs", prefs = prefs or {} })
    end)
end, false)

-- NUI Callbacks
RegisterNUICallback("closeEmail", function(_, cb)
    SetNuiFocus(false, false)
    cb("ok")
end)

RegisterNUICallback("login", function(data, cb)
    QBCore.Functions.TriggerCallback("qb-email:login", function(ok, payload)
        if ok and payload and payload.token then
            sessionToken = payload.token
            SetResourceKvp(sessionTokenKey, sessionToken)
            SendNUIMessage({ action = "loginOk", address = payload.address })
        else
            SendNUIMessage({ action = "loginFail", reason = payload or "Login failed" })
        end
    end, data)
    cb("ok")
end)

RegisterNUICallback("register", function(data, cb)
    TriggerServerEvent("qb-email:register", data)
    cb("ok")
end)

RegisterNUICallback("getEmails", function(_, cb)
    QBCore.Functions.TriggerCallback("qb-email:getEmails", function(emails)
        SendNUIMessage({ action = "emails", emails = emails or {} })
    end)
    cb("ok")
end)

RegisterNUICallback("sendEmail", function(data, cb)
    TriggerServerEvent("qb-email:sendEmail", data)
    cb("ok")
end)

RegisterNUICallback("savePrefs", function(data, cb)
    TriggerServerEvent("qb-email:savePrefs", data)
    cb("ok")
end)

RegisterNUICallback("addLabel", function(data, cb)
    local name = data and data.name or ""
    TriggerServerEvent("qb-email:addLabel", name)
    cb("ok")
end)

RegisterNUICallback("addFilter", function(data, cb)
    TriggerServerEvent("qb-email:addFilter", data or {})
    cb("ok")
end)

-- Events from server
RegisterNetEvent("qb-email:login-ok", function(payload)
    if payload and payload.token then
        sessionToken = payload.token
        SetResourceKvp(sessionTokenKey, sessionToken)
    end
    SendNUIMessage({ action = "loginOk", address = payload and payload.address or nil })
end)

RegisterNetEvent("qb-email:notify", function(msg, t)
    local typ = t or "primary"
    TriggerEvent("QBCore:Notify", msg, typ)
end)

RegisterNetEvent("qb-email:newEmail", function(email)
    SendNUIMessage({ action = "newEmail", email = email })
    TriggerEvent("QBCore:Notify", "New email from " .. (email.sender or "Unknown"), "success")
end)


-- Command to close email panel
RegisterCommand("closeemail", function()
    SetNuiFocus(false, false)
    SendNUIMessage({ action = 'closeEmail' })
    SendNUIMessage({ action = 'hardHide' })
    SendNUIMessage({ action = 'closeCompose' })
end, false)


RegisterNUICallback("getSentEmails", function(_, cb)
    QBCore.Functions.TriggerCallback("qb-email:getSentEmails", function(emails)
        SendNUIMessage({ action = "sentEmails", emails = emails or {} })
    end)
    cb("ok")
end)


RegisterNUICallback("getDrafts", function(_, cb)
    QBCore.Functions.TriggerCallback("qb-email:getDrafts", function(drafts)
        SendNUIMessage({ action = "drafts", emails = drafts or {} })
    end)
    cb("ok")
end)

RegisterNUICallback("saveDraft", function(data, cb)
    TriggerServerEvent("qb-email:saveDraft", data or {})
    cb("ok")
end)

RegisterNUICallback("openDraft", function(data, cb)
    QBCore.Functions.TriggerCallback("qb-email:getDraftById", function(d)
        if d then
            SendNUIMessage({ action = "openDraft", id = d.id, to = d.to_address, subject = d.subject, body = d.body })
        end
    end, data and data.id or 0)
    cb("ok")
end)


RegisterNUICallback("getSent", function(_, cb)
    QBCore.Functions.TriggerCallback("qb-email:getSent", function(emails)
        SendNUIMessage({ action = "sent", emails = emails or {} })
    end)
    cb("ok")
end)



RegisterNUICallback("deleteEmail", function(data, cb)
    TriggerServerEvent("qb-email:deleteEmail", data or {})
    cb("ok")
end)


RegisterNUICallback("getTrash", function(_, cb)
    QBCore.Functions.TriggerCallback("qb-email:getTrash", function(emails)
        SendNUIMessage({ action = "trashEmails", emails = emails or {} })
    end)
    cb("ok")
end)


RegisterNUICallback("restoreEmail", function(data, cb)
    TriggerServerEvent("qb-email:restoreEmail", data or {})
    cb("ok")
end)


RegisterNUICallback("logout", function(_, cb)
    TriggerServerEvent("qb-email:logout")
    cb("ok")
end)
