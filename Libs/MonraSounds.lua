-- MonraSounds: the "you won" / "you did not win" sounds a player can pick, shared by Monra addons.
--
-- Public API:
--   MonraSounds.PROTOCOL                 -- integer API version (1)
--   MonraSounds.Choices(kind, locale)    -- kind "win" | "lose" -> { { value, label }, ... } for a settings dropdown;
--                                           the first is "default", the last "off"
--   MonraSounds.Label(id, locale)        -- the choice's name (locale such as "plPL"; default: the game's)
--   MonraSounds.Play(id, ...)            -- plays the picked sound. "off" plays nothing. "default" (or an id this
--                                           version does not know) plays the first of the SOUNDKIT names in ... that
--                                           the game has: the addon's own sound.
--
-- All sounds are the game's own (SOUNDKIT), nothing is shipped.

local S = {}
MonraSounds = S
S.PROTOCOL = 1

local KIT = {
    epic = "UI_EPICLOOT_TOAST",
    legendary = "UI_LEGENDARY_LOOT_TOAST",
    chest = "UI_GARRISON_COMMAND_TABLE_CHEST_UNLOCK_GOLD_SUCCESS",
    quest = "IG_QUEST_LIST_COMPLETE",
    worldquest = "UI_WORLDQUEST_COMPLETE",
    success = "UI_GARRISON_MISSION_COMPLETE_MISSION_SUCCESS",
    ready = "READY_CHECK",
    fail = "UI_GARRISON_MISSION_COMPLETE_ENCOUNTER_FAIL",
    denied = "LFG_DENIED",
    bong = "IG_QUEST_LOG_ABANDON_QUEST",
    soft = "IG_MAINMENU_CLOSE",
    coin = "LOOT_WINDOW_COIN_SOUND",
}

local ORDER = {
    win = { "default", "legendary", "chest", "quest", "worldquest", "success", "ready", "off" },
    lose = { "default", "fail", "denied", "soft", "coin", "off" },
}

-- names, in the order of KEYS
local KEYS = { "default", "off", "epic", "legendary", "chest", "quest", "worldquest", "success", "ready", "fail",
    "denied", "bong", "soft", "coin" }
local NAMES = {
    enUS = { "Default", "Off", "Epic loot", "Legendary loot", "Treasure chest", "Quest complete",
        "World quest complete", "Mission success", "Ready check", "Mission failed", "Refusal", "Bong", "Soft click",
        "Coins" },
    deDE = { "Standard", "Aus", "Epische Beute", "Legendäre Beute", "Schatztruhe", "Quest abgeschlossen",
        "Weltquest abgeschlossen", "Mission erfolgreich", "Bereitschaftscheck", "Mission gescheitert", "Ablehnung",
        "Gong", "Leises Klicken", "Münzen" },
    frFR = { "Par défaut", "Désactivé", "Butin épique", "Butin légendaire", "Coffre au trésor", "Quête terminée",
        "Expédition terminée", "Mission réussie", "Appel", "Mission échouée", "Refus", "Gong", "Clic discret",
        "Pièces" },
    esES = { "Predeterminado", "Desactivado", "Botín épico", "Botín legendario", "Cofre del tesoro",
        "Misión completada", "Misión del mundo completada", "Encargo con éxito", "Comprobación de disposición",
        "Encargo fallido", "Rechazo", "Gong", "Clic suave", "Monedas" },
    itIT = { "Predefinito", "Disattivato", "Bottino epico", "Bottino leggendario", "Forziere", "Missione completata",
        "Missione mondiale completata", "Incarico riuscito", "Appello", "Incarico fallito", "Rifiuto", "Gong",
        "Clic leggero", "Monete" },
    ptBR = { "Padrão", "Desligado", "Saque épico", "Saque lendário", "Baú do tesouro", "Missão concluída",
        "Missão mundial concluída", "Sucesso na missão", "Verificação de prontidão", "Falha na missão", "Recusa",
        "Gongo", "Clique suave", "Moedas" },
    ruRU = { "По умолчанию", "Выкл.", "Эпическая добыча", "Легендарная добыча", "Сундук с сокровищами",
        "Задание выполнено", "Локальное задание выполнено", "Миссия выполнена", "Проверка готовности",
        "Миссия провалена", "Отказ", "Гонг", "Тихий щелчок", "Монеты" },
    koKR = { "기본값", "끔", "영웅 전리품", "전설 전리품", "보물 상자", "퀘스트 완료", "전역 퀘스트 완료", "임무 성공",
        "전투 준비 확인", "임무 실패", "거절", "둔탁한 종소리", "가벼운 클릭", "동전" },
    zhCN = { "默认", "关闭", "史诗战利品", "传说战利品", "宝箱", "任务完成", "世界任务完成", "任务成功", "就位确认",
        "任务失败", "拒绝", "低沉提示音", "轻响", "金币" },
    zhTW = { "預設", "關閉", "史詩戰利品", "傳說戰利品", "寶箱", "任務完成", "世界任務完成", "任務成功", "團隊確認",
        "任務失敗", "拒絕", "低沉提示音", "輕響", "金幣" },
}
NAMES.esMX = NAMES.esES

function S.Label(id, locale)
    local names = NAMES[locale or (GetLocale and GetLocale())] or NAMES.enUS
    for i = 1, #KEYS do
        if KEYS[i] == id then
            return names[i]
        end
    end
    return tostring(id)
end

-- what each kind's "default" sounds like, named in the list so the player knows what it is
local DEFAULT_IS = { win = "epic", lose = "bong" }

function S.Choices(kind, locale)
    local list = {}
    for _, id in ipairs(ORDER[kind] or {}) do
        local label = S.Label(id, locale)
        if id == "default" then
            label = label .. " (" .. S.Label(DEFAULT_IS[kind], locale) .. ")"
        end
        list[#list + 1] = { id, label }
    end
    return list
end

local function PlayKit(name)
    local sound = name and SOUNDKIT and SOUNDKIT[name]
    if sound and PlaySound then
        pcall(PlaySound, sound)
        return true
    end
    return false
end

function S.Play(id, ...)
    if id == "off" or (KIT[id] and PlayKit(KIT[id])) then
        return
    end
    for i = 1, select("#", ...) do
        if PlayKit((select(i, ...))) then
            return
        end
    end
end
