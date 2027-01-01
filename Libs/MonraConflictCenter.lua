-- MonraConflictCenter: one "who does what" window for Monratis' addons (Monra Bag System, Quest Tracker Pro,
-- Who Won That). Every addon ships this same file; the newest copy loaded wins (like LibStub), so the window,
-- its look and the login question are one, whichever of the addons are installed.
--
-- An addon registers a provider:
--   MonraConflictCenter:Register({
--       folder = "MonraUIBags",          -- addon folder name
--       title = "Monra Bag System",         -- shown name
--       command = "/eb conflicts",          -- optional, named in the chat line
--       Rows = function() return rows end,  -- rows in effect now, see below
--       Choose = function(id, choice) end,  -- choice "us", "them" or nil (ask again); return true when a /reload is needed
--       MarkAsked = function(id) end,       -- optional: the row was shown to the player
--       NewNotes = function() return { "text", ... } end, -- optional: new automatic notes, not told yet (marked told)
--       Busy = function() return bool end,  -- optional: true holds the login line and question back (a setup guide)
--   })
-- A row: { id, label (feature, localized), us, them (shown names), choice = "us"|"them"|nil, asked = bool,
--          auto = true for our own addons settling it (no choice), note = text, hint = optional extra text,
--          feature = stable feature id, owner / off = shown names of the addon doing it / stepping aside (auto rows),
--          offFolder = their whole addon, turned off for this character when "us" is picked, ourFolder = the same
--          for "them" (the center does it, offers the reload and undoes it when the answer changes),
--          usName / themName = longer names for the notes when the buttons carry short ones }
-- A provider may also lend a saved table: Store = function() return db.centerStore end (the center's own
-- questions remember there which were shown).
-- The window has one card per other addon: its shared jobs, and a button that turns that whole addon off.
-- The center asks on its own about an EllesmereUI module and a whole addon made for the same job (MODULE_PAIRS).
-- Automatic rows of several addons about the same feature and owner are shown as one line.
-- Contract: D:\ai\INTEGRATION_CONTRACT.md, "Conflict handling".
local MINOR = 12

local old = _G.MonraConflictCenter
if type(old) == "table" and (tonumber(old.minor) or 0) >= MINOR then return end

local C = type(old) == "table" and old or {}
_G.MonraConflictCenter = C
C.minor = MINOR
C.providers = type(C.providers) == "table" and C.providers or {}

local CloseOnEscape = MonraErrors and MonraErrors.CloseOnEscape

-- One look for all of them: the shared theme (MonraTheme.lua); without it, the default one.
local Theme = MonraTheme
local STYLE = Theme and Theme.STYLE or {
    bg = { 0.055, 0.055, 0.065, 0.97 },
    panel = { 0.09, 0.09, 0.105, 1 },
    panelHi = { 0.12, 0.12, 0.14, 1 },
    border = { 0.24, 0.24, 0.27, 1 },
    accent = { 0.95, 0.77, 0.30, 1 },
    text = { 0.92, 0.92, 0.92, 1 },
    dim = { 0.62, 0.62, 0.66, 1 },
    good = { 0.45, 0.82, 0.50, 1 },
}
C.STYLE = STYLE

local STRINGS = {
    enUS = {
        title = "Who does what",
        sub = "When two addons do the same job, pick which one does it.",
        ask = "Needs your answer",
        chosen = "Your choices",
        auto = "Settled automatically",
        none = "Nothing is done twice. No conflicts right now.",
        insteadOf = "instead of %s",
        reload = "Reload UI",
        reloadNote = "A change needs a UI reload.",
        close = "Close",
        again = "Ask again",
        chat = "%s Type %s to see who does what.",
        chatAsk = "%d question(s) about addons doing the same thing are waiting.",
        bothRun = "Both run now.",
        turnsOff = "The one you do not pick is turned off for this character (after a UI reload).",
        pickOff = "Picking %s turns %s off for this character (after a UI reload).",
        offAfterReload = "%s is off for this character after a UI reload.",
        stillOn = "%s still runs: pick %s again to turn it off.",
        turnOff = "Turn off addon",
        turnOn = "Turn on addon",
        oursForAll = "Ours for all",
        waiting = "%d to answer",
        nothing = "Does none of the same jobs as ours.",
        f_nameplates = "Nameplates",
        f_meters = "Damage meter",
        f_unitframes = "Unit frames",
        f_raidframes = "Party and raid frames",
        f_actionbars = "Action bars",
        f_chat = "Chat window",
        f_minimap = "Minimap",
        f_tracker = "Quest tracker",
        f_bags = "Bag window",
        f_groupfinder = "Group finder",
        f_buffs = "Buffs",
        seen = "%s also takes this part of the game's screen over. Turning it off stops everything else it does too.",
        f_auctions = "Auction house",
        f_controller = "Controller and gamepad",
    },
    deDE = {
        title = "Wer macht was",
        sub = "Machen zwei Addons dieselbe Aufgabe, wähle, welches sie übernimmt.",
        ask = "Braucht deine Antwort",
        chosen = "Deine Wahl",
        auto = "Automatisch geregelt",
        none = "Nichts wird doppelt gemacht. Derzeit keine Konflikte.",
        insteadOf = "statt %s",
        reload = "UI neu laden",
        reloadNote = "Eine Änderung braucht ein Neuladen der UI.",
        close = "Schließen",
        again = "Erneut fragen",
        chat = "%s Gib %s ein, um zu sehen, wer was macht.",
        chatAsk = "%d Frage(n) zu Addons, die dasselbe tun, warten.",
        bothRun = "Beide laufen gerade.",
        turnsOff = "Das nicht gewählte wird für diesen Charakter ausgeschaltet (nach einem Neuladen der UI).",
        pickOff = "Mit %s wird %s für diesen Charakter ausgeschaltet (nach einem Neuladen der UI).",
        offAfterReload = "%s ist nach einem Neuladen der UI für diesen Charakter aus.",
        stillOn = "%s läuft noch: wähle erneut %s, um es auszuschalten.",
        turnOff = "Addon ausschalten",
        turnOn = "Addon einschalten",
        oursForAll = "Überall unsere",
        waiting = "%d offen",
        nothing = "Macht nichts doppelt mit unseren.",
        f_nameplates = "Namensplaketten",
        f_meters = "Schadensmesser",
        f_unitframes = "Einheitenfenster",
        f_raidframes = "Gruppen- und Schlachtzugsfenster",
        f_actionbars = "Aktionsleisten",
        f_chat = "Chatfenster",
        f_minimap = "Minikarte",
        f_tracker = "Questtracker",
        f_bags = "Taschenfenster",
        f_groupfinder = "Gruppensuche",
        f_buffs = "Buffs",
        seen = "%s übernimmt diesen Teil der Spieloberfläche ebenfalls. Abschalten beendet auch alles andere, was es tut.",
        f_auctions = "Auktionshaus",
        f_controller = "Controller und Gamepad",
    },
    frFR = {
        title = "Qui fait quoi",
        sub = "Quand deux addons font le même travail, choisissez lequel le fait.",
        ask = "Attend votre réponse",
        chosen = "Vos choix",
        auto = "Réglé automatiquement",
        none = "Rien n'est fait deux fois. Aucun conflit pour l'instant.",
        insteadOf = "au lieu de %s",
        reload = "Recharger l'IU",
        reloadNote = "Un changement nécessite de recharger l'interface.",
        close = "Fermer",
        again = "Redemander",
        chat = "%s Tapez %s pour voir qui fait quoi.",
        chatAsk = "%d question(s) sur des addons qui font la même chose attendent.",
        bothRun = "Les deux fonctionnent.",
        turnsOff = "Celui que vous ne choisissez pas est désactivé pour ce personnage (après rechargement de l'interface).",
        pickOff = "Choisir %s désactive %s pour ce personnage (après rechargement de l'interface).",
        offAfterReload = "%s sera désactivé pour ce personnage après rechargement de l'interface.",
        stillOn = "%s fonctionne encore : choisissez à nouveau %s pour le désactiver.",
        turnOff = "Désactiver l'addon",
        turnOn = "Activer l'addon",
        oursForAll = "Les nôtres partout",
        waiting = "%d à répondre",
        nothing = "Ne fait rien en double avec les nôtres.",
        f_nameplates = "Barres d'info",
        f_meters = "Compteur de dégâts",
        f_unitframes = "Cadres d'unité",
        f_raidframes = "Cadres de groupe et de raid",
        f_actionbars = "Barres d'action",
        f_chat = "Fenêtre de discussion",
        f_minimap = "Minicarte",
        f_tracker = "Suivi des quêtes",
        f_bags = "Fenêtre des sacs",
        f_groupfinder = "Recherche de groupe",
        f_buffs = "Améliorations",
        seen = "%s remplace aussi cette partie de l'interface du jeu. Le désactiver arrête aussi tout le reste.",
        f_auctions = "Hôtel des ventes",
        f_controller = "Manette",
    },
    esES = {
        title = "Quién hace qué",
        sub = "Cuando dos addons hacen la misma tarea, elige cuál la hace.",
        ask = "Necesita tu respuesta",
        chosen = "Tus elecciones",
        auto = "Resuelto automáticamente",
        none = "Nada se hace dos veces. Ahora no hay conflictos.",
        insteadOf = "en lugar de %s",
        reload = "Recargar IU",
        reloadNote = "Un cambio necesita recargar la interfaz.",
        close = "Cerrar",
        again = "Preguntar otra vez",
        chat = "%s Escribe %s para ver quién hace qué.",
        chatAsk = "%d pregunta(s) sobre addons que hacen lo mismo esperan.",
        bothRun = "Ahora funcionan los dos.",
        turnsOff = "El que no elijas se desactiva para este personaje (tras recargar la interfaz).",
        pickOff = "Elegir %s desactiva %s para este personaje (tras recargar la interfaz).",
        offAfterReload = "%s estará desactivado para este personaje tras recargar la interfaz.",
        stillOn = "%s sigue activo: elige %s otra vez para desactivarlo.",
        turnOff = "Desactivar addon",
        turnOn = "Activar addon",
        oursForAll = "Los nuestros en todo",
        waiting = "%d por responder",
        nothing = "No repite nada de lo nuestro.",
        f_nameplates = "Placas de nombre",
        f_meters = "Medidor de daño",
        f_unitframes = "Marcos de unidad",
        f_raidframes = "Marcos de grupo y banda",
        f_actionbars = "Barras de acción",
        f_chat = "Ventana de chat",
        f_minimap = "Minimapa",
        f_tracker = "Seguimiento de misiones",
        f_bags = "Ventana de bolsas",
        f_groupfinder = "Buscador de grupo",
        f_buffs = "Beneficios",
        seen = "%s también ocupa esta parte de la pantalla del juego. Desactivarlo detiene además todo lo demás que hace.",
        f_auctions = "Casa de subastas",
        f_controller = "Mando",
    },
    itIT = {
        title = "Chi fa cosa",
        sub = "Quando due addon fanno lo stesso lavoro, scegli quale lo fa.",
        ask = "Serve la tua risposta",
        chosen = "Le tue scelte",
        auto = "Risolto automaticamente",
        none = "Niente viene fatto due volte. Nessun conflitto ora.",
        insteadOf = "invece di %s",
        reload = "Ricarica IU",
        reloadNote = "Una modifica richiede di ricaricare l'interfaccia.",
        close = "Chiudi",
        again = "Chiedi di nuovo",
        chat = "%s Scrivi %s per vedere chi fa cosa.",
        chatAsk = "%d domanda/e su addon che fanno la stessa cosa in attesa.",
        bothRun = "Ora funzionano entrambi.",
        turnsOff = "Quello che non scegli viene disattivato per questo personaggio (dopo il ricaricamento dell'interfaccia).",
        pickOff = "Scegliendo %s, %s viene disattivato per questo personaggio (dopo il ricaricamento dell'interfaccia).",
        offAfterReload = "%s sarà disattivato per questo personaggio dopo il ricaricamento dell'interfaccia.",
        stillOn = "%s è ancora attivo: scegli di nuovo %s per disattivarlo.",
        turnOff = "Disattiva addon",
        turnOn = "Attiva addon",
        oursForAll = "I nostri per tutto",
        waiting = "%d da rispondere",
        nothing = "Non fa nulla in comune coi nostri.",
        f_nameplates = "Barre dei nomi",
        f_meters = "Misuratore dei danni",
        f_unitframes = "Riquadri unità",
        f_raidframes = "Riquadri di gruppo e incursione",
        f_actionbars = "Barre delle azioni",
        f_chat = "Finestra di chat",
        f_minimap = "Minimappa",
        f_tracker = "Tracciamento missioni",
        f_bags = "Finestra delle borse",
        f_groupfinder = "Ricerca gruppi",
        f_buffs = "Benefici",
        seen = "%s occupa anch'esso questa parte dello schermo di gioco. Disattivarlo ferma anche tutto il resto.",
        f_auctions = "Casa d'aste",
        f_controller = "Controller",
    },
    ptBR = {
        title = "Quem faz o quê",
        sub = "Quando dois addons fazem o mesmo trabalho, escolha qual deles faz.",
        ask = "Precisa da sua resposta",
        chosen = "Suas escolhas",
        auto = "Resolvido automaticamente",
        none = "Nada é feito duas vezes. Nenhum conflito agora.",
        insteadOf = "em vez de %s",
        reload = "Recarregar IU",
        reloadNote = "Uma mudança precisa recarregar a interface.",
        close = "Fechar",
        again = "Perguntar de novo",
        chat = "%s Digite %s para ver quem faz o quê.",
        chatAsk = "%d pergunta(s) sobre addons que fazem a mesma coisa aguardando.",
        bothRun = "Os dois estão ativos.",
        turnsOff = "O que você não escolher é desativado para este personagem (após recarregar a interface).",
        pickOff = "Escolher %s desativa %s para este personagem (após recarregar a interface).",
        offAfterReload = "%s ficará desativado para este personagem após recarregar a interface.",
        stillOn = "%s continua ativo: escolha %s de novo para desativar.",
        turnOff = "Desativar addon",
        turnOn = "Ativar addon",
        oursForAll = "Os nossos em tudo",
        waiting = "%d a responder",
        nothing = "Não faz nada igual aos nossos.",
        f_nameplates = "Placas de identificação",
        f_meters = "Medidor de dano",
        f_unitframes = "Quadros de unidade",
        f_raidframes = "Quadros de grupo e raide",
        f_actionbars = "Barras de ação",
        f_chat = "Janela de bate-papo",
        f_minimap = "Minimapa",
        f_tracker = "Rastreador de missões",
        f_bags = "Janela de bolsas",
        f_groupfinder = "Localizador de grupos",
        f_buffs = "Bônus",
        seen = "%s também assume esta parte da tela do jogo. Desativá-lo para tudo o mais que ele faz.",
        f_auctions = "Casa de leilões",
        f_controller = "Controle",
    },
    ruRU = {
        title = "Кто что делает",
        sub = "Если два аддона делают одно и то же, выберите, какой из них будет это делать.",
        ask = "Нужен ваш ответ",
        chosen = "Ваш выбор",
        auto = "Решено автоматически",
        none = "Ничего не делается дважды. Конфликтов нет.",
        insteadOf = "вместо %s",
        reload = "Перезагрузить UI",
        reloadNote = "Изменение требует перезагрузки интерфейса.",
        close = "Закрыть",
        again = "Спросить снова",
        chat = "%s Введите %s, чтобы увидеть, кто что делает.",
        chatAsk = "Ждут вопросов об аддонах, делающих одно и то же: %d.",
        bothRun = "Сейчас работают оба.",
        turnsOff = "Невыбранный будет отключён для этого персонажа (после перезагрузки интерфейса).",
        pickOff = "Выбор %s отключает %s для этого персонажа (после перезагрузки интерфейса).",
        offAfterReload = "%s будет отключён для этого персонажа после перезагрузки интерфейса.",
        stillOn = "%s всё ещё работает: выберите %s ещё раз, чтобы отключить.",
        turnOff = "Отключить аддон",
        turnOn = "Включить аддон",
        oursForAll = "Везде наши",
        waiting = "Ждут ответа: %d",
        nothing = "Не делает того же, что наши.",
        f_nameplates = "Индикаторы здоровья",
        f_meters = "Измеритель урона",
        f_unitframes = "Рамки юнитов",
        f_raidframes = "Рамки группы и рейда",
        f_actionbars = "Панели команд",
        f_chat = "Окно чата",
        f_minimap = "Миникарта",
        f_tracker = "Отслеживание заданий",
        f_bags = "Окно сумок",
        f_groupfinder = "Поиск группы",
        f_buffs = "Баффы",
        seen = "%s тоже заменяет эту часть интерфейса игры. Отключение прекратит и всё остальное, что он делает.",
        f_auctions = "Аукцион",
        f_controller = "Контроллер",
    },
    koKR = {
        title = "누가 무엇을 하나",
        sub = "두 애드온이 같은 일을 하면 어느 쪽이 할지 고르세요.",
        ask = "답변 필요",
        chosen = "선택한 항목",
        auto = "자동으로 정리됨",
        none = "중복 작업이 없습니다. 현재 충돌 없음.",
        insteadOf = "%s 대신",
        reload = "UI 재시작",
        reloadNote = "변경 사항을 적용하려면 UI를 재시작해야 합니다.",
        close = "닫기",
        again = "다시 묻기",
        chat = "%s 누가 무엇을 하는지 보려면 %s 입력.",
        chatAsk = "같은 일을 하는 애드온에 대한 질문 %d개가 대기 중입니다.",
        bothRun = "지금은 둘 다 작동합니다.",
        turnsOff = "선택하지 않은 쪽은 이 캐릭터에서 꺼집니다 (UI 재시작 후).",
        pickOff = "%s 선택 시 이 캐릭터에서 %s|1이;가; 꺼집니다 (UI 재시작 후).",
        offAfterReload = "UI를 재시작하면 이 캐릭터에서 %s|1이;가; 꺼집니다.",
        stillOn = "%s|1이;가; 아직 작동 중입니다. 끄려면 %s|1을;를; 다시 선택하세요.",
        turnOff = "애드온 끄기",
        turnOn = "애드온 켜기",
        oursForAll = "모두 우리 것",
        waiting = "답변 %d개",
        nothing = "우리와 겹치는 기능이 없습니다.",
        f_nameplates = "이름표",
        f_meters = "피해량 측정기",
        f_unitframes = "개체 창",
        f_raidframes = "파티 및 공격대 창",
        f_actionbars = "행동 단축바",
        f_chat = "대화창",
        f_minimap = "미니맵",
        f_tracker = "퀘스트 추적기",
        f_bags = "가방 창",
        f_groupfinder = "파티 찾기",
        f_buffs = "버프",
        seen = "%s도 게임 화면의 이 부분을 대신합니다. 끄면 다른 기능도 모두 멈춥니다.",
        f_auctions = "경매장",
        f_controller = "컨트롤러",
    },
    zhCN = {
        title = "谁来做什么",
        sub = "两个插件做同样的事时，选择由哪一个来做。",
        ask = "需要你的回答",
        chosen = "你的选择",
        auto = "已自动处理",
        none = "没有重复的功能。目前没有冲突。",
        insteadOf = "代替 %s",
        reload = "重载界面",
        reloadNote = "有更改需要重载界面。",
        close = "关闭",
        again = "重新询问",
        chat = "%s 输入 %s 查看谁来做什么。",
        chatAsk = "有 %d 个关于插件功能重复的问题等待回答。",
        bothRun = "目前两者都在运行。",
        turnsOff = "未选择的一方将对此角色停用（重载界面后）。",
        pickOff = "选择 %s 会对此角色停用 %s（重载界面后）。",
        offAfterReload = "重载界面后，%s 将对此角色停用。",
        stillOn = "%s 仍在运行：再次选择 %s 以停用它。",
        turnOff = "停用插件",
        turnOn = "启用插件",
        oursForAll = "全部用我们的",
        waiting = "待回答 %d",
        nothing = "与我们的插件没有重复功能。",
        f_nameplates = "姓名板",
        f_meters = "伤害统计",
        f_unitframes = "单位框体",
        f_raidframes = "小队和团队框体",
        f_actionbars = "动作条",
        f_chat = "聊天窗口",
        f_minimap = "小地图",
        f_tracker = "任务追踪",
        f_bags = "背包窗口",
        f_groupfinder = "队伍查找器",
        f_buffs = "增益效果",
        seen = "%s 也接管了游戏界面的这一部分。关闭它会让它的其他功能一并停止。",
        f_auctions = "拍卖行",
        f_controller = "手柄",
    },
    zhTW = {
        title = "誰來做什麼",
        sub = "兩個插件做同樣的事時，選擇由哪一個來做。",
        ask = "需要你的回答",
        chosen = "你的選擇",
        auto = "已自動處理",
        none = "沒有重複的功能。目前沒有衝突。",
        insteadOf = "取代 %s",
        reload = "重新載入介面",
        reloadNote = "有變更需要重新載入介面。",
        close = "關閉",
        again = "重新詢問",
        chat = "%s 輸入 %s 查看誰來做什麼。",
        chatAsk = "有 %d 個關於插件功能重複的問題等待回答。",
        bothRun = "目前兩者都在執行。",
        turnsOff = "未選擇的一方將對此角色停用（重新載入介面後）。",
        pickOff = "選擇 %s 會對此角色停用 %s（重新載入介面後）。",
        offAfterReload = "重新載入介面後，%s 將對此角色停用。",
        stillOn = "%s 仍在執行：再次選擇 %s 以停用它。",
        turnOff = "停用插件",
        turnOn = "啟用插件",
        oursForAll = "全部用我們的",
        waiting = "待回答 %d",
        nothing = "與我們的插件沒有重複功能。",
        f_nameplates = "名條",
        f_meters = "傷害統計",
        f_unitframes = "單位框架",
        f_raidframes = "隊伍和團隊框架",
        f_actionbars = "快捷列",
        f_chat = "聊天視窗",
        f_minimap = "小地圖",
        f_tracker = "任務追蹤",
        f_bags = "背包視窗",
        f_groupfinder = "隊伍搜尋器",
        f_buffs = "增益效果",
        seen = "%s 也接管了遊戲介面的這一部分。關閉它會讓它的其他功能一併停止。",
        f_auctions = "拍賣場",
        f_controller = "手把",
    },
    plPL = {
        title = "Kto co robi",
        sub = "Gdy dwa addony robią to samo, wybierz, który ma to robić.",
        ask = "Czeka na twoją odpowiedź",
        chosen = "Twoje wybory",
        auto = "Ustalone automatycznie",
        none = "Nic nie jest robione dwa razy. Brak konfliktów.",
        insteadOf = "zamiast %s",
        reload = "Przeładuj UI",
        reloadNote = "Zmiana wymaga przeładowania UI.",
        close = "Zamknij",
        again = "Zapytaj ponownie",
        chat = "%s Wpisz %s, aby zobaczyć, kto co robi.",
        chatAsk = "Czeka pytań o addony robiące to samo: %d.",
        bothRun = "Teraz działają oba.",
        turnsOff = "Ten, którego nie wybierzesz, zostanie wyłączony dla tej postaci (po przeładowaniu UI).",
        pickOff = "Wybór %s wyłącza %s dla tej postaci (po przeładowaniu UI).",
        offAfterReload = "%s będzie wyłączony dla tej postaci po przeładowaniu UI.",
        stillOn = "%s nadal działa: wybierz ponownie %s, aby go wyłączyć.",
        turnOff = "Wyłącz addon",
        turnOn = "Włącz addon",
        oursForAll = "Nasze we wszystkim",
        waiting = "do decyzji: %d",
        nothing = "Nie robi nic tego samego co nasze.",
        f_nameplates = "Paski nad postaciami (nameplates)",
        f_meters = "Licznik obrażeń",
        f_unitframes = "Ramki jednostek",
        f_raidframes = "Ramki drużyny i rajdu",
        f_actionbars = "Paski akcji",
        f_chat = "Okno czatu",
        f_minimap = "Minimapa",
        f_tracker = "Tracker questów",
        f_bags = "Okno torby",
        f_groupfinder = "Wyszukiwarka grup",
        f_buffs = "Buffy",
        seen = "%s też przejmuje tę część ekranu gry. Wyłączenie zatrzyma też wszystko inne, co robi.",
        f_auctions = "Dom aukcyjny",
        f_controller = "Kontroler i gamepad",
    },
}
STRINGS.esMX = STRINGS.esES

local function T(key)
    local loc = type(GetLocale) == "function" and GetLocale() or "enUS"
    local s = STRINGS[loc] or STRINGS.enUS
    return s[key] or STRINGS.enUS[key]
end
C.T = T

local function Hex(c)
    local function byte(v) return math.floor(v * 255 + 0.5) end
    return string.format("ff%02x%02x%02x", byte(c[1]), byte(c[2]), byte(c[3]))
end

---------------------------------------------------------------------------
-- Providers
---------------------------------------------------------------------------

function C:Register(provider)
    if type(provider) ~= "table" or type(provider.folder) ~= "string" or type(provider.Rows) ~= "function" then
        return
    end
    for i, p in ipairs(self.providers) do
        if p.folder == provider.folder then
            self.providers[i] = provider
            return
        end
    end
    self.providers[#self.providers + 1] = provider
    table.sort(self.providers, function(a, b) return a.folder < b.folder end)
end

-- (caught, so one addon's error keeps the window working, but still told to the error handler)
local function Told(ok, err)
    if not ok and geterrorhandler then geterrorhandler()(err) end
end

local function SafeRows(p, cache)
    if cache and cache[p] then return cache[p] end
    local ok, rows = pcall(p.Rows)
    Told(ok, rows)
    if not ok or type(rows) ~= "table" then
        if cache then cache[p] = {} end
        return {}
    end
    local out = {}
    for _, r in ipairs(rows) do
        if type(r) == "table" and r.id ~= nil then out[#out + 1] = r end
    end
    if cache then cache[p] = out end
    return out
end

-- The shown name of an addon folder, when one of our providers is that addon.
function C:TitleOf(folder)
    for _, p in ipairs(self.providers) do
        if p.folder == folder then return p.title or folder end
    end
    return folder
end

-- Feature, owner and the addon stepping aside of an automatic row. Older providers do not send them, so they are
-- read from the row's parts: an id "feature>offFolder" (the owner's row), or us = the provider stepping aside and
-- them = the owner.
local function AutoParts(center, p, r)
    local id = tostring(r.id)
    local feature = r.feature or id:match("^([^>]+)") or id
    local offFolder = id:match(">(.+)$")
    local owner = r.owner or (offFolder and (p.title or p.folder)) or r.them or (p.title or p.folder)
    local off = r.off or (offFolder and center:TitleOf(offFolder)) or r.us or (p.title or p.folder)
    return tostring(feature), tostring(owner), tostring(off)
end

-- Every row of every addon, split in three lists of { provider, row, key } items. Automatic rows about the same
-- feature and owner are one item: `offs` lists every addon that steps aside, the owner's own row gives the label.
function C:Collect(cache)
    local ask, chosen, auto = {}, {}, {}
    local merged = {}
    for _, p in ipairs(self.providers) do
        for _, r in ipairs(SafeRows(p, cache)) do
            if r.auto then
                local feature, owner, off = AutoParts(self, p, r)
                local key = "auto:" .. feature .. ">" .. owner
                local item = merged[key]
                if not item then
                    item = { provider = p, row = r, key = key, owner = owner, offs = {}, auto = true }
                    merged[key] = item
                    auto[#auto + 1] = item
                elseif (p.title or p.folder) == owner then
                    item.provider, item.row = p, r
                end
                local known = false
                for _, o in ipairs(item.offs) do known = known or o == off end
                if not known and off ~= owner then item.offs[#item.offs + 1] = off end
            else
                local item = { provider = p, row = r, key = p.folder .. ":" .. tostring(r.id) }
                if r.choice == "us" or r.choice == "them" then
                    chosen[#chosen + 1] = item
                else
                    ask[#ask + 1] = item
                end
            end
        end
    end
    return ask, chosen, auto
end

---------------------------------------------------------------------------
-- Whole addons and modules: turned off (or back on) in the addon list for this character, the way the game's
-- AddOns list and EllesmereUI's own module switch do it. It takes effect after a UI reload.
---------------------------------------------------------------------------

C.pendingOff = type(C.pendingOff) == "table" and C.pendingOff or {}

local function AddonLoaded(folder)
    local CA = C_AddOns
    local fn = (CA and CA.IsAddOnLoaded) or IsAddOnLoaded
    if not fn then return false end
    local ok, loaded = pcall(fn, folder)
    return ok and loaded and true or false
end
C.AddonLoaded = AddonLoaded

-- An addon's shown name: its title without color codes, else its folder.
local function AddonTitle(folder)
    local CA = C_AddOns
    local fn = (CA and CA.GetAddOnMetadata) or GetAddOnMetadata
    local ok, title = false, nil
    if fn then ok, title = pcall(fn, folder, "Title") end
    if not ok or type(title) ~= "string" or title == "" then return folder end
    title = title:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("^%s+", ""):gsub("%s+$", "")
    return title ~= "" and title or folder
end

function C:SetAddonOn(folder, on)
    local CA = C_AddOns
    local fn = on and ((CA and CA.EnableAddOn) or EnableAddOn) or ((CA and CA.DisableAddOn) or DisableAddOn)
    if not fn then return false end
    -- this character: the game's own AddOns list names it by GUID (a name does nothing there)
    local who = (UnitGUID and UnitGUID("player")) or (UnitName and UnitName("player")) or nil
    if not pcall(fn, folder, who) then return false end
    if CA and CA.SaveAddOns then pcall(CA.SaveAddOns) end
    -- EllesmereUI's own switch marks its bags as the player's pick, so its start-up check leaves them alone
    if folder == "EllesmereUIBags" and type(_G.EllesmereUIDB) == "table" then _G.EllesmereUIDB.bagsUserChosen = true end
    if on then self.pendingOff[folder] = nil else self.pendingOff[folder] = true end
    self.needReload = true
    return true
end

-- A row may name the addon that stops when a side is picked: offFolder (theirs, when "us" is picked) and
-- ourFolder (when "them" is picked). An earlier pick of this session is undone when the answer changes.
local function ApplyFolders(center, row, choice)
    if type(row) ~= "table" then return end
    local keep = { [tostring(row.offFolder)] = choice == "us", [tostring(row.ourFolder)] = choice == "them" }
    -- pairs, not ipairs: a row may name only ourFolder
    for _, folder in pairs({ row.offFolder, row.ourFolder }) do
        if folder and center.pendingOff[folder] and not keep[folder] then center:SetAddonOn(folder, true) end
    end
    if choice == "us" and row.offFolder and not center.pendingOff[row.offFolder] then
        center:SetAddonOn(row.offFolder, false)
    elseif choice == "them" and row.ourFolder and not center.pendingOff[row.ourFolder] then
        center:SetAddonOn(row.ourFolder, false)
    end
end

local function CallChoose(center, provider, id, choice, row)
    if type(provider.Choose) == "function" then
        local ok, reload = pcall(provider.Choose, id, choice)
        Told(ok, reload)
        if ok and reload then center.needReload = true end
    end
    ApplyFolders(center, row, choice)
end

function C:Choose(provider, id, choice, row)
    CallChoose(self, provider, id, choice, row)
    if self.frame and self.frame:IsShown() then self:Refresh(true) end
end

-- One card: ours does every job the two share (the button in its caption).
function C:ChooseAllOurs(items)
    for _, item in ipairs(items) do
        if item.row.choice ~= "us" then CallChoose(self, item.provider, item.row.id, "us", item.row) end
    end
    if self.frame and self.frame:IsShown() then self:Refresh(true) end
end

-- A table kept between sessions for the center's own questions: the first provider that lends one.
function C:Store()
    for _, p in ipairs(self.providers) do
        if type(p.Store) == "function" then
            local ok, t = pcall(p.Store)
            if ok and type(t) == "table" then return t end
        end
    end
    self.sessionStore = self.sessionStore or {}
    return self.sessionStore
end

---------------------------------------------------------------------------
-- The center's own questions: an EllesmereUI module and a whole addon made for the same job, both loaded
-- (EllesmereUI Nameplates and Plater). The one not picked is turned off for this character.
---------------------------------------------------------------------------

local MODULE_PAIRS = {
    { id = "nameplates", label = "f_nameplates", module = "EllesmereUINameplates",
        rivals = { "Plater", "Platynator", "Kui_Nameplates", "TidyPlates_ThreatPlates", "ThreatPlates", "NeatPlates",
            "TidyPlates" } },
    { id = "meters", label = "f_meters", module = "EllesmereUIDamageMeters",
        rivals = { "Details", "Skada", "Recount", "ControllerForever_Meter" } },
    { id = "unitframes", label = "f_unitframes", module = "EllesmereUIUnitFrames",
        rivals = { "ShadowedUnitFrames", "PitBull4", "Stuf", "UnhaltedUnitFrames" } },
    { id = "raidframes", label = "f_raidframes", module = "EllesmereUIRaidFrames",
        rivals = { "Cell", "Grid2", "VuhDo", "HealBot" } },
    { id = "actionbars", label = "f_actionbars", module = "EllesmereUIActionBars",
        rivals = { "Bartender4", "Dominos", "ConsolePort_Bar", "DeckUI" } },
    { id = "chat", label = "f_chat", module = "EllesmereUIChat", rivals = { "Prat-3.0", "Chattynator" } },
    { id = "minimap", label = "f_minimap", module = "EllesmereUIMinimap", rivals = { "SexyMap", "BasicMinimap" } },
    { id = "tracker", label = "f_tracker", module = "EllesmereUIQuestTracker", rivals = { "!KalielsTracker" } },
    { id = "bags", label = "f_bags", module = "EllesmereUIBags",
        rivals = { "Bagnon", "Baganator", "AdiBags", "ArkInventory", "BetterBags", "Combuctor", "Sorted",
            "ControllerForever_Bags", "ControllerCompanion_Bags" } },
    -- (the filter works inside the game's window, LFGForever has its own: not two of one thing)
    { id = "groupfinder", label = "f_groupfinder", module = "EllesmereUIGroupFinder",
        rivals = { "PremadeGroupsFilter", "LFGForever" }, apart = true },
    { id = "auctions", label = "f_auctions",
        rivals = { "Auctionator", "AuctionMaster", "ControllerForever_AuctionHouse", "ControllerCompanion_Auction" } },
    { id = "controller", label = "f_controller",
        rivals = { "ControllerForever", "ConsolePort", "EasyController", "DeckKit" } },
}
C.MODULE_PAIRS = MODULE_PAIRS

-- Short names where a title is long or odd.
local SHORT = {
    EllesmereUI = "EllesmereUI", ElvUI = "ElvUI", GW2_UI = "GW2 UI", Tukui = "Tukui",
    ["!KalielsTracker"] = "Kaliel's Tracker", ["Prat-3.0"] = "Prat", ["Kui_Nameplates"] = "KuiNameplates",
    TidyPlates_ThreatPlates = "Threat Plates", ThreatPlates = "Threat Plates", Details = "Details!",
    ShadowedUnitFrames = "Shadowed UF",
    ControllerForever = "Controller Forever",
    ControllerForever_Bags = "Controller Forever Bags",
    ControllerForever_AuctionHouse = "Controller Forever AH",
    ControllerForever_WindowSkins = "Controller Forever Skins",
    ControllerForever_Meter = "Controller Forever Meter",
    ControllerForever_LootRoll = "Controller Forever Loot",
    ConsolePort = "ConsolePort",
    ConsolePort_Bar = "ConsolePort Bar",
    EasyController = "Easy Controller",
    ControllerCompanion = "Controller Companion",
    ControllerCompanion_Bags = "Controller Companion Bags",
    ControllerCompanion_Auction = "Controller Companion AH",
    DeckUI = "DeckUI",
    DeckKit = "DeckKit",
}

local function ShortName(folder)
    return SHORT[folder] or AddonTitle(folder)
end
C.ShortName = ShortName

C.pairPick = type(C.pairPick) == "table" and C.pairPick or {}

local function PairAsked()
    local store = C:Store()
    if type(store.pairsAsked) ~= "table" then store.pairsAsked = {} end
    return store.pairsAsked
end

-- One question: `keep` is the "us" side of the row, `other` the "them" side; the one not picked is turned off.
local function PairRow(id, label, keep, other, us, third)
    local pick = C.pairPick[id]
    return { id = id, label = T(label), us = us, them = ShortName(other), usName = ShortName(keep), choice = pick,
        asked = PairAsked()[id] == true, note = pick == nil and T("bothRun") or nil, offFolder = other,
        ourFolder = keep, third = third }
end

local function PairRows()
    local rows = {}
    for _, pair in ipairs(MODULE_PAIRS) do
        local loaded = {}
        for _, rival in ipairs(pair.rivals) do
            if AddonLoaded(rival) then loaded[#loaded + 1] = rival end
        end
        if pair.module and AddonLoaded(pair.module) then
            for _, rival in ipairs(loaded) do
                -- the button says "EllesmereUI" (the row names the job), the notes the module's full name
                rows[#rows + 1] = PairRow(pair.id .. ":" .. rival, pair.label, pair.module, rival, "EllesmereUI")
            end
        end
        -- and two of the others with each other, with or without EllesmereUI
        if not pair.apart then
            for i = 1, #loaded do
                for j = i + 1, #loaded do
                    rows[#rows + 1] = PairRow(pair.id .. ":" .. loaded[i] .. "+" .. loaded[j], pair.label, loaded[i],
                        loaded[j], ShortName(loaded[i]), true)
                end
            end
        end
    end
    return rows
end

local function ChoosePair(id, choice) C.pairPick[id] = choice end
local function MarkPairAsked(id) PairAsked()[id] = true end

C:Register({
    folder = "~Modules", title = "Addons",
    Rows = PairRows,
    Choose = ChoosePair,
    MarkAsked = MarkPairAsked,
})

---------------------------------------------------------------------------
-- Addons nobody listed (MonraDetect): two that took the same part of the game's screen. Only what no other row
-- already speaks of, and never decided without the player.
---------------------------------------------------------------------------

local function Monra(folder) return folder:find("^Monra") ~= nil end

local function DetectedRows()
    local detect = _G.MonraDetect
    if not detect then return {} end
    local listed = {}
    for _, p in ipairs(C.providers) do
        if p.folder ~= "~Detected" then
            for _, r in ipairs(SafeRows(p)) do
                if r.folder then listed[r.folder] = true end
                if r.offFolder then listed[r.offFolder] = true end
            end
        end
    end
    local rows, owners = {}, detect.Owners()
    for _, job in ipairs({ "unitframes", "raidframes", "actionbars", "buffs", "minimap", "tracker", "bags" }) do
        local ours, others = nil, {}
        for _, folder in ipairs(owners[job] or {}) do
            if Monra(folder) or folder == "QuestTrackerPro" then
                ours = ours or folder
            elseif AddonLoaded(folder) then
                others[#others + 1] = folder
            end
        end
        local function ask(keep, other)
            if listed[other] or listed[keep] then return end
            local us = Monra(keep) and "Monra UI" or ShortName(keep)
            local row = PairRow("seen:" .. job .. ":" .. keep .. "+" .. other, "f_" .. job, keep, other, us, true)
            if row.choice == nil then row.note = string.format(T("seen"), ShortName(other)) end
            rows[#rows + 1] = row
        end
        for i, other in ipairs(others) do
            if ours then ask(ours, other) end
            for j = i + 1, #others do ask(other, others[j]) end
        end
    end
    return rows
end

C:Register({
    folder = "~Detected", title = "Addons",
    Rows = DetectedRows,
    Choose = ChoosePair,
    MarkAsked = MarkPairAsked,
})

---------------------------------------------------------------------------
-- Whole addons: every other interface addon that is loaded (or was turned off here) can be turned off completely.
---------------------------------------------------------------------------

local INTERFACES = { "EllesmereUI", "ElvUI", "GW2_UI", "Tukui", "Plater", "HealKit", "Posty_Forever",
    "ControllerForever" }
local OURS = { MonraUI = true, MonraLibraries = true, QuestTrackerPro = true, WhoWonThat = true,
    MonraUtilities = true, PrivateFriendsList = true }

-- The addon a module belongs to: turning that one off takes its modules with it.
local function Root(folder)
    return folder:match("^(EllesmereUI)") or folder:match("^(ElvUI)") or folder:match("^(ControllerForever)")
        or folder
end

-- A new array of { folder, name, off } for the window; off = turned off here (now or after the reload).
function C:WholeAddons(cache)
    local found, turned = {}, {}
    local function add(folder)
        if type(folder) ~= "string" then return end
        folder = Root(folder)
        if not (OURS[folder] or folder:match("^Monra")) then found[folder] = true end
    end
    for _, folder in ipairs(INTERFACES) do
        if AddonLoaded(folder) then add(folder) end
    end
    for _, p in ipairs(self.providers) do
        for _, r in ipairs(SafeRows(p, cache)) do
            add(r.folder); add(r.offFolder)
        end
        local ok, store
        if type(p.Store) == "function" then ok, store = pcall(p.Store) end
        if ok and type(store) == "table" and type(store.wholeOff) == "table" then
            for folder in pairs(store.wholeOff) do turned[folder] = true; found[folder] = true end
        end
    end
    local out = {}
    for folder in pairs(found) do
        -- turned on again in the game's AddOns list since: no longer ours to show as off
        local off = self.pendingOff[folder] or (turned[folder] and not AddonLoaded(folder)) or false
        out[#out + 1] = { folder = folder, name = ShortName and ShortName(folder) or folder, off = off and true or false }
    end
    table.sort(out, function(a, b) return a.name < b.name end)
    return out
end

function C:SetWholeAddon(folder, on)
    if not self:SetAddonOn(folder, on) then return end
    if on then
        for _, p in ipairs(self.providers) do
            local ok, store
            if type(p.Store) == "function" then ok, store = pcall(p.Store) end
            if ok and type(store) == "table" and type(store.wholeOff) == "table" then store.wholeOff[folder] = nil end
        end
    else
        local store = self:Store()
        if type(store.wholeOff) ~= "table" then store.wholeOff = {} end
        store.wholeOff[folder] = true
    end
    if self.frame and self.frame:IsShown() then self:Refresh(true) end
end

---------------------------------------------------------------------------
-- Widgets
---------------------------------------------------------------------------

local function Fill(region, c, a)
    if Theme then return Theme.Fill(region, c, a) end
    region:SetColorTexture(c[1], c[2], c[3], a or c[4] or 1)
end

local function Border(frame, c, a)
    if frame.cfcEdges then
        for _, e in ipairs(frame.cfcEdges) do Fill(e, c, a) end
        return
    end
    local edges = {}
    for i = 1, 4 do
        local t = frame:CreateTexture(nil, "BORDER")
        Fill(t, c, a)
        edges[i] = t
    end
    edges[1]:SetPoint("TOPLEFT"); edges[1]:SetPoint("TOPRIGHT"); edges[1]:SetHeight(1)
    edges[2]:SetPoint("BOTTOMLEFT"); edges[2]:SetPoint("BOTTOMRIGHT"); edges[2]:SetHeight(1)
    edges[3]:SetPoint("TOPLEFT"); edges[3]:SetPoint("BOTTOMLEFT"); edges[3]:SetWidth(1)
    edges[4]:SetPoint("TOPRIGHT"); edges[4]:SetPoint("BOTTOMRIGHT"); edges[4]:SetWidth(1)
    frame.cfcEdges = edges
end

local function TextColor(fs, c)
    if Theme then return Theme.Text(fs, c) end
    fs:SetTextColor(c[1], c[2], c[3], c[4] or 1)
end

local function Text(parent, font, color, size)
    local fs = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlight")
    if size then
        local path, _, flags = fs:GetFont()
        if path then fs:SetFont(path, size, flags) end
    end
    local c = color or STYLE.text
    TextColor(fs, c)
    fs:SetJustifyH("LEFT")
    return fs
end

local function Dim(fs) TextColor(fs, STYLE.dim) end

-- A flat button; `selected` fills it with the accent.
local function FlatButton(parent, label, width, height)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(width or 110, height or 22)
    b.bg = b:CreateTexture(nil, "BACKGROUND")
    b.bg:SetAllPoints()
    b.label = Text(b, "GameFontHighlightSmall")
    b.label:SetPoint("LEFT", 6, 0)
    b.label:SetPoint("RIGHT", -6, 0)
    b.label:SetJustifyH("CENTER")
    if b.label.SetWordWrap then b.label:SetWordWrap(false) end
    b.label:SetText(label)
    function b:SetSelected(on)
        self.selected = on and true or false
        if on then
            Fill(self.bg, STYLE.accent, 0.45)
            Border(self, STYLE.accent)
            TextColor(self.label, { 1, 1, 1 })
        else
            Fill(self.bg, STYLE.panel)
            Border(self, STYLE.border)
            TextColor(self.label, STYLE.text)
        end
    end
    b:SetScript("OnEnter", function(self)
        if not self.selected then
            Border(self, STYLE.accent, 0.7)
            TextColor(self.label, STYLE.text)
        end
    end)
    b:SetScript("OnLeave", function(self) self:SetSelected(self.selected) end)
    b:SetSelected(false)
    return b
end
C.FlatButton = FlatButton

-- A borderless text button (secondary actions): dim, white on hover.
local function LinkButton(parent, label)
    local b = CreateFrame("Button", nil, parent)
    b.label = Text(b, "GameFontHighlightSmall", STYLE.dim)
    b.label:SetPoint("CENTER")
    function b:SetLabel(text)
        self.label:SetText(text)
        self:SetSize(math.ceil(self.label:GetStringWidth()) + 12, 22)
    end
    b:SetScript("OnEnter", function(self) TextColor(self.label, { 1, 1, 1 }) end)
    b:SetScript("OnLeave", function(self) Dim(self.label) end)
    b:SetLabel(label)
    return b
end

---------------------------------------------------------------------------
-- Window
---------------------------------------------------------------------------

local WIDTH, PAD = 660, 18
local BODY = WIDTH - 2 * PAD        -- width of the list; its scroll bar sits in the right margin
local SIDE = 150                   -- width of one half of the "who does it" switch
local MAXVIEW, FOOT = 520, 52
local HEAD = 40                    -- height of a card's caption

-- The list's scroll bar: a thin thumb that follows the wheel and can be dragged.
local function UpdateBar(f)
    local view, total = f.viewHeight or 1, f.body:GetHeight()
    local max = math.max(0, total - view)
    if max <= 0 then
        f.track:Hide()
        f.scroll:SetVerticalScroll(0)
        return
    end
    f.track:Show()
    local thumb = math.max(24, view * view / total)
    f.thumb:SetHeight(thumb)
    local pos = (view - thumb) * (f.scroll:GetVerticalScroll() / max)
    f.thumb:ClearAllPoints()
    f.thumb:SetPoint("TOP", f.track, "TOP", 0, -pos)
end

local function ScrollTo(f, value)
    local max = math.max(0, f.body:GetHeight() - (f.viewHeight or 1))
    f.scroll:SetVerticalScroll(math.min(max, math.max(0, value)))
    UpdateBar(f)
end

local function CreateScrollBar(f)
    f.track = CreateFrame("Frame", nil, f)
    f.track:SetWidth(4)
    f.track:SetPoint("TOPLEFT", f.scroll, "TOPRIGHT", 6, 0)
    f.track:SetPoint("BOTTOMLEFT", f.scroll, "BOTTOMRIGHT", 6, 0)
    f.track.bg = f.track:CreateTexture(nil, "BACKGROUND")
    f.track.bg:SetAllPoints()
    Fill(f.track.bg, STYLE.panel)
    f.thumb = CreateFrame("Frame", nil, f.track)
    f.thumb:SetWidth(4)
    f.thumb.bg = f.thumb:CreateTexture(nil, "ARTWORK")
    f.thumb.bg:SetAllPoints()
    Fill(f.thumb.bg, STYLE.border)
    f.thumb:EnableMouse(true)
    f.thumb:SetScript("OnEnter", function(t) Fill(t.bg, STYLE.accent) end)
    f.thumb:SetScript("OnLeave", function(t) if not t.drag then Fill(t.bg, STYLE.border) end end)
    local function DragThumb(t)
        if not t.drag then return end
        local _, y = GetCursorPosition()
        local view, total = f.viewHeight or 1, f.body:GetHeight()
        local room = view - t:GetHeight()
        if room <= 0 then return end
        local moved = t.drag.y - y / t:GetEffectiveScale()
        ScrollTo(f, t.drag.scroll + moved * (total - view) / room)
    end
    f.thumb:SetScript("OnMouseDown", function(t)
        local _, y = GetCursorPosition()
        t.drag = { y = y / t:GetEffectiveScale(), scroll = f.scroll:GetVerticalScroll() }
        t:SetScript("OnUpdate", DragThumb)
    end)
    f.thumb:SetScript("OnMouseUp", function(t)
        t.drag = nil
        t:SetScript("OnUpdate", nil)
        Fill(t.bg, STYLE.border)
    end)
    f.thumb:SetScript("OnHide", function(t)
        t.drag = nil
        t:SetScript("OnUpdate", nil)
    end)
    f.track:Hide()
end

local function ShowNote(r)
    if not (GameTooltip and r.tip) then return end
    GameTooltip:SetOwner(r, "ANCHOR_RIGHT")
    GameTooltip:SetText(r.tip, 1, 1, 1, 1, true)
    GameTooltip:Show()
end

local function HideNote()
    if GameTooltip then GameTooltip:Hide() end
end

---------------------------------------------------------------------------
-- Controller: up and down move by whole lines, the pad's buttons act on the focused line and are drawn on what
-- they press.
---------------------------------------------------------------------------

local function Unmark(f)
    local pad = _G.MonraGamepad
    for i, widget in ipairs(f.padMarked or {}) do
        if pad and pad.MarkButton then pad.MarkButton(widget, nil) end
        f.padMarked[i] = nil
    end
end

local function Mark(f, widget, key, point, x, size)
    local pad = _G.MonraGamepad
    if not (widget and widget:IsShown() and pad and pad.MarkButton) then return end
    pad.MarkButton(widget, key, { point = point, x = x, y = 0, size = size or 22 })
    f.padMarked = f.padMarked or {}
    f.padMarked[#f.padMarked + 1] = widget
end

-- The marks that stay whatever has the focus, then those of the focused line.
local function MarkFocus(f, row)
    Unmark(f)
    local pad = _G.MonraGamepad
    if not (pad and pad.IsGamepadStyle and pad.IsGamepadStyle()) then return end
    Mark(f, f.close, "PAD2", "LEFT", 14)
    local data = row and row.pad
    if not data then return end
    if data.head then Mark(f, row.toggle, "PAD1", "LEFT", 14) end
    if data.choice then
        Mark(f, row.us, "PADDLEFT", "LEFT", 14, 32)
        Mark(f, row.them, "PADDRIGHT", "RIGHT", -14, 32)
        Mark(f, row.again, "PAD4", "LEFT", -8)
    end
    Mark(f, data.all, "PAD3", "LEFT", -8)
end

local function Click(button)
    local onClick = button and button:IsShown() and button:GetScript("OnClick")
    if onClick then onClick(button, "LeftButton") end
end

-- Puts the focused line in view, with its section's caption when it is the first one under it.
local function ShowLine(f, row)
    local top, bodyTop = row:GetTop(), f.body:GetTop()
    if not (top and bodyTop) then return end
    local y, height = bodyTop - top, row:GetHeight() or 24
    local at, view = f.scroll:GetVerticalScroll() or 0, f.viewHeight or 1
    if y < at + 32 then
        ScrollTo(f, y - 32)
    elseif y + height > at + view - 16 then
        ScrollTo(f, y + height - view + 16)
    end
end

function C:Create()
    if self.frame then return self.frame end
    local f = CreateFrame("Frame", "MonraConflictCenterFrame", UIParent)
    f:SetSize(WIDTH, 300)
    f:SetPoint("CENTER")
    f:SetFrameStrata("DIALOG")
    f:SetToplevel(true)
    f:EnableMouse(true)
    f:SetMovable(true)
    f:SetClampedToScreen(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    if MonraScale then MonraScale.Register(f, { fit = true }) end
    f.bg = f:CreateTexture(nil, "BACKGROUND")
    f.bg:SetAllPoints()
    Fill(f.bg, STYLE.bg)
    Border(f, STYLE.border)
    f.stripe = f:CreateTexture(nil, "ARTWORK")
    f.stripe:SetPoint("TOPLEFT", 1, -1)
    f.stripe:SetPoint("TOPRIGHT", -1, -1)
    f.stripe:SetHeight(2)
    Fill(f.stripe, STYLE.accent)

    f.title = Text(f, "GameFontNormalLarge", STYLE.accent)
    f.title:SetPoint("TOPLEFT", PAD, -PAD)
    f.title:SetText(T("title"))
    f.sub = Text(f, "GameFontHighlightSmall", STYLE.dim)
    f.sub:SetPoint("TOPLEFT", f.title, "BOTTOMLEFT", 0, -6)
    f.sub:SetWidth(WIDTH - 2 * PAD - 24)
    f.sub:SetText(T("sub"))

    f.closeX = FlatButton(f, "X", 22, 22)
    f.closeX:SetPoint("TOPRIGHT", -10, -10)
    f.closeX:SetScript("OnClick", function() f:Hide() end)

    f.scroll = CreateFrame("ScrollFrame", nil, f)
    f.scroll:SetPoint("TOPLEFT", PAD, -70)
    f.scroll:SetPoint("BOTTOMRIGHT", -PAD, FOOT + 6)
    f.body = CreateFrame("Frame", nil, f.scroll)
    f.body:SetSize(BODY, 10)
    f.scroll:SetScrollChild(f.body)
    f.scroll:EnableMouseWheel(true)
    f.scroll:SetScript("OnMouseWheel", function(s, delta) ScrollTo(f, s:GetVerticalScroll() - delta * 40) end)
    CreateScrollBar(f)

    f.footLine = f:CreateTexture(nil, "ARTWORK")
    f.footLine:SetPoint("BOTTOMLEFT", PAD, FOOT)
    f.footLine:SetPoint("BOTTOMRIGHT", -PAD, FOOT)
    f.footLine:SetHeight(1)
    Fill(f.footLine, STYLE.border)
    f.close = FlatButton(f, T("close"), 110, 24)
    f.close:SetPoint("BOTTOMRIGHT", -PAD, 13)
    f.close:SetScript("OnClick", function() f:Hide() end)
    f.reload = FlatButton(f, T("reload"), 120, 24)
    f.reload:SetPoint("RIGHT", f.close, "LEFT", -8, 0)
    f.reload:SetSelected(true)
    f.reload:SetScript("OnClick", function()
        if C_UI and C_UI.Reload then C_UI.Reload() elseif ReloadUI then ReloadUI() end
    end)
    f.reloadNote = Text(f, "GameFontHighlightSmall", STYLE.accent)
    f.reloadNote:SetPoint("LEFT", f, "BOTTOMLEFT", PAD, 13 + 12)
    f.reloadNote:SetPoint("RIGHT", f.reload, "LEFT", -8, 0)
    f.reloadNote:SetText(T("reloadNote"))

    f.pool = {}
    if MonraGamepad and MonraGamepad.AttachNav then
        local padBar = MonraGamepad.CreatePromptBar(f, {
            { key = "D-Pad", label = "Move / pick" },
            { key = "A", label = "Switch" },
            { key = "X", label = "Ours for all" },
            { key = "Y", label = "Ask again" },
            { key = "LB", label = "Previous" },
            { key = "RB", label = "Next section" },
            { key = "B", label = "Close" },
        }, { text = STYLE.text, dim = STYLE.dim, height = 24, below = true })
        local hovered
        local function Hover(row)
            if hovered and hovered ~= row then HideNote() end
            hovered = row
            if row and row.tip then ShowNote(row) end
        end
        f.gamepadNav = MonraGamepad.AttachNav(f, {
            promptBar = padBar,
            ringColor = STYLE.accent,
            getItems = function()
                local items = {}
                for i = 1, #(f.padLines or {}) do items[i] = f.padLines[i] end
                if f.reload:IsShown() then items[#items + 1] = f.reload end
                return items
            end,
            startIndex = function()
                for i, line in ipairs(f.padLines or {}) do
                    if line.pad.choice then return i end
                end
                return 1
            end,
            onFocus = function(item)
                if item ~= f.reload then ShowLine(f, item) end
                MarkFocus(f, item)
                Hover(item)
            end,
            onMove = function(dir)
                if dir ~= "LEFT" and dir ~= "RIGHT" then return false end
                local item = f.padLines[f.gamepadNav.GetIndex()]
                if item and item.pad.choice then
                    local side = dir == "LEFT" and item.us or item.them
                    if not side.selected then Click(side) end
                end
                return true
            end,
            onConfirm = function(item)
                if item == f.reload then
                    Click(item)
                elseif item.pad.head then
                    Click(item.toggle)
                elseif item.pad.choice then
                    Click(item.us.selected and item.them or item.us)
                end
            end,
            onX = function(item) if item and item.pad then Click(item.pad.all) end end,
            onY = function(item) if item and item.pad and item.pad.choice then Click(item.again) end end,
            onTab = function(delta)
                local lines, at = f.padLines, f.gamepadNav.GetIndex()
                local here = lines[at] and lines[at].pad.section or (delta > 0 and math.huge or 0)
                local want = here + delta
                if delta > 0 and want > (f.padSections or 0) then want = 1 end
                if delta < 0 and want < 1 then want = f.padSections or 1 end
                for i = 1, #lines do
                    if lines[i].pad.section == want then return f.gamepadNav.SetIndex(i) end
                end
            end,
            onPage = function(delta)
                ScrollTo(f, (f.scroll:GetVerticalScroll() or 0) + delta * 120)
            end,
            onCancel = function() f:Hide() end,
        })
        f:HookScript("OnHide", function() Unmark(f); Hover(nil) end)
        if MonraGamepad.OnStyleChanged then
            MonraGamepad.OnStyleChanged(function(isPad)
                if not isPad then Unmark(f); Hover(nil) end
            end)
        end
    end
    f:Hide()
    if CloseOnEscape then
        CloseOnEscape(f, "MonraConflictCenterFrame")
    elseif UISpecialFrames then
        table.insert(UISpecialFrames, "MonraConflictCenterFrame")
    end
    self.frame = f
    return f
end

-- A card's caption: the other addon's name, how many questions wait, and on the right "Ours for all" and the
-- button for the whole addon. The automatic list uses it without buttons.
local function Header(f, i, y, info)
    local h = f.pool["h" .. i]
    if not h then
        h = CreateFrame("Frame", nil, f.body)
        h:SetHeight(HEAD)
        h.bg = h:CreateTexture(nil, "BACKGROUND")
        h.bg:SetAllPoints()
        h.stripe = h:CreateTexture(nil, "ARTWORK")
        h.stripe:SetPoint("TOPLEFT")
        h.stripe:SetPoint("BOTTOMLEFT")
        h.stripe:SetWidth(3)
        h.text = Text(h, "GameFontNormalLarge", STYLE.text)
        h.text:SetPoint("LEFT", 14, 0)
        h.count = Text(h, "GameFontHighlightSmall", STYLE.accent)
        h.count:SetPoint("LEFT", h.text, "RIGHT", 10, 0)
        h.toggle = FlatButton(h, "", SIDE, 24)
        h.toggle:SetPoint("RIGHT", -10, 0)
        h.all = LinkButton(h, "")
        f.pool["h" .. i] = h
    end
    h:ClearAllPoints()
    h:SetPoint("TOPLEFT", 0, -y)
    h:SetPoint("TOPRIGHT", 0, -y)
    Fill(h.bg, STYLE.panelHi)
    Fill(h.stripe, STYLE.accent)
    h.text:SetText(info.title)
    h.count:SetText(info.count or "")
    local toggle = info.toggle
    if toggle then
        h.toggle.label:SetText(T(toggle.off and "turnOn" or "turnOff"))
        h.toggle:SetSelected(toggle.off)
        h.toggle:SetScript("OnClick", toggle.click)
    end
    h.toggle:SetShown(toggle ~= nil)
    h.all:ClearAllPoints()
    if toggle then h.all:SetPoint("RIGHT", h.toggle, "LEFT", -10, 0) else h.all:SetPoint("RIGHT", -10, 0) end
    if info.onAll then
        h.all:SetLabel(T("oursForAll"))
        h.all:SetScript("OnClick", info.onAll)
    end
    h.all:SetShown(info.onAll ~= nil)
    h:Show()
    return y + HEAD + 2
end

local function RowFrame(f, key)
    local r = f.pool[key]
    if r then return r, false end
    r = CreateFrame("Frame", nil, f.body)
    r.bg = r:CreateTexture(nil, "BACKGROUND")
    r.bg:SetAllPoints()
    r.mark = r:CreateTexture(nil, "ARTWORK")
    r.mark:SetPoint("TOPLEFT")
    r.mark:SetPoint("BOTTOMLEFT")
    r.mark:SetWidth(2)
    Fill(r.mark, STYLE.accent)
    r.label = Text(r, "GameFontHighlight")
    r.note = Text(r, "GameFontHighlightSmall", STYLE.dim)
    r.hint = Text(r, "GameFontHighlightSmall", STYLE.accent)
    r.owner = Text(r, "GameFontHighlightSmall", STYLE.good)
    r.owner:SetJustifyH("RIGHT")
    r.offs = Text(r, "GameFontHighlightSmall", STYLE.dim)
    r.offs:SetJustifyH("RIGHT")
    if r.owner.SetWordWrap then r.owner:SetWordWrap(false); r.offs:SetWordWrap(false) end
    f.pool[key] = r
    return r, true
end

local function Place(r, y)
    r:ClearAllPoints()
    r:SetPoint("TOPLEFT", 0, -y)
    r:SetPoint("TOPRIGHT", 0, -y)
    r:Show()
end

-- A question or a choice: the feature and why on the left, the "who does it" switch on the right.
local function ChoiceRow(center, f, i, y, item, open)
    local r, new = RowFrame(f, "r" .. i)
    if new or not r.us then
        r.us = FlatButton(r, "", SIDE, 24)
        r.them = FlatButton(r, "", SIDE, 24)
        r.them:SetPoint("TOPRIGHT", -10, -10)
        r.us:SetPoint("RIGHT", r.them, "LEFT", 1, 0) -- one two-sided switch
        r.again = LinkButton(r, T("again"))
        r.again:SetPoint("RIGHT", r.us, "LEFT", -6, 0)
    end
    local row, p = item.row, item.provider
    Place(r, y)
    Fill(r.bg, STYLE.panel)
    r.mark:SetShown(open and row.choice == nil)
    r.owner:Hide(); r.offs:Hide()
    r.tip = nil
    r:EnableMouse(false)
    r:SetScript("OnEnter", nil)
    r:SetScript("OnLeave", nil)

    r.us.label:SetText(tostring(row.us or p.title or "?"))
    r.them.label:SetText(tostring(row.them or "?"))
    r.us:SetSelected(row.choice == "us")
    r.them:SetSelected(row.choice == "them")
    r.us:SetScript("OnClick", function() center:Choose(p, row.id, "us", row) end)
    r.them:SetScript("OnClick", function() center:Choose(p, row.id, "them", row) end)
    r.again:SetScript("OnClick", function() center:Choose(p, row.id, nil, row) end)
    r.us:Show(); r.them:Show()
    r.again:SetShown(row.choice ~= nil)

    local left = 14
    local textW = BODY - left - 10 - 2 * SIDE - 12 - (row.choice ~= nil and (r.again:GetWidth() + 6) or 0)
    r.label:ClearAllPoints()
    r.label:SetPoint("TOPLEFT", left, -10)
    r.label:SetWidth(textW)
    r.label:SetText(tostring(row.label or row.feature or row.id))
    TextColor(r.label, STYLE.text)
    local textH = r.label:GetStringHeight()
    local note, hint = row.note, row.hint
    -- a whole addon stops with a pick: say which, before and after
    local usName, themName = row.usName or row.us or p.title, row.themName or row.them
    local pending = (row.offFolder and center.pendingOff[row.offFolder] and themName)
        or (row.ourFolder and center.pendingOff[row.ourFolder] and usName)
    local still = (row.choice == "us" and row.offFolder and AddonLoaded(row.offFolder) and themName)
        or (row.choice == "them" and row.ourFolder and AddonLoaded(row.ourFolder) and usName)
    if pending then
        hint = string.format(T("offAfterReload"), tostring(pending))
    elseif still then
        -- turned back on by hand since: the same pick turns it off again
        local pick = row.choice == "us" and (row.us or p.title) or row.them
        hint = string.format(T("stillOn"), tostring(still), tostring(pick))
    elseif row.choice == nil and (row.offFolder or row.ourFolder) then
        local more = (row.offFolder and row.ourFolder) and T("turnsOff")
            or string.format(T("pickOff"), tostring(row.us or p.title), tostring(themName))
        note = note and (note .. " " .. more) or more
    end
    r.note:ClearAllPoints()
    r.note:SetPoint("TOPLEFT", r.label, "BOTTOMLEFT", 0, -3)
    r.note:SetWidth(textW)
    r.note:SetText(note or "")
    r.note:SetShown(note ~= nil)
    if note then textH = textH + 3 + r.note:GetStringHeight() end
    if textH < 24 then
        -- a short text sits level with the switch
        r.label:SetPoint("TOPLEFT", left, -(10 + math.floor((24 - textH) / 2)))
    end
    local h = math.max(10 + 24 + 10, 10 + textH + 10)
    r.hint:ClearAllPoints()
    if hint then
        r.hint:SetPoint("TOPLEFT", left, -(h - 3))
        r.hint:SetWidth(BODY - left - 10)
        r.hint:SetText(tostring(hint))
        r.hint:Show()
        h = h - 3 + r.hint:GetStringHeight() + 9
    else
        r.hint:Hide()
    end
    r:SetHeight(h)
    if type(p.MarkAsked) == "function" and not row.asked then pcall(p.MarkAsked, row.id) end
    return y + h + 2
end

-- An automatic one: one line, the feature on the left, who does it (and instead of whom) on the right; the
-- providers' notes in a tooltip.
local function AutoRow(f, i, y, item, odd)
    local r = RowFrame(f, "r" .. i)
    local row = item.row
    Place(r, y)
    Fill(r.bg, odd and STYLE.panel or STYLE.panelHi)
    Border(r, STYLE.bg)
    r.mark:Hide()
    r.note:Hide(); r.hint:Hide()
    if r.us then r.us:Hide(); r.them:Hide(); r.again:Hide() end

    -- right side: who does it (green), then instead of whom (dim)
    local maxW = math.floor(BODY * 0.6)
    r.offs:ClearAllPoints()
    r.offs:SetPoint("RIGHT", -10, 0)
    r.offs:SetWidth(0)
    r.offs:SetText(#item.offs > 0 and string.format(T("insteadOf"), table.concat(item.offs, ", ")) or "")
    local offsW = #item.offs > 0 and math.min(math.ceil(r.offs:GetStringWidth()) + 2, maxW - 60) or 0
    r.offs:SetWidth(math.max(offsW, 1))
    r.offs:SetShown(offsW > 0)
    r.owner:ClearAllPoints()
    if offsW > 0 then r.owner:SetPoint("RIGHT", r.offs, "LEFT", -6, 0) else r.owner:SetPoint("RIGHT", -10, 0) end
    r.owner:SetWidth(0)
    r.owner:SetText(item.owner)
    r.owner:Show()
    local ownerW = math.min(math.ceil(r.owner:GetStringWidth()) + 2, maxW - offsW)
    r.owner:SetWidth(ownerW)
    ownerW = ownerW + (offsW > 0 and offsW + 6 or 0)
    r.label:ClearAllPoints()
    r.label:SetPoint("LEFT", 12, 0)
    r.label:SetWidth(BODY - 12 - 10 - ownerW - 12)
    if r.label.SetWordWrap then r.label:SetWordWrap(false) end
    r.label:SetText(tostring(row.label or row.feature or row.id))
    TextColor(r.label, STYLE.text)
    r:SetHeight(28)
    r.tip = row.note and tostring(row.note) or nil
    r:EnableMouse(r.tip ~= nil)
    r:SetScript("OnEnter", ShowNote)
    r:SetScript("OnLeave", HideNote)
    return y + 28
end

-- A card without a shared job: one quiet line under its caption.
local function EmptyRow(f, i, y)
    local r = f.pool["e" .. i]
    if not r then
        r = CreateFrame("Frame", nil, f.body)
        r.bg = r:CreateTexture(nil, "BACKGROUND")
        r.bg:SetAllPoints()
        r.label = Text(r, "GameFontHighlightSmall", STYLE.dim)
        r.label:SetPoint("LEFT", 14, 0)
        r:SetHeight(30)
        f.pool["e" .. i] = r
    end
    Place(r, y)
    Fill(r.bg, STYLE.panel)
    r.label:SetText(T("nothing"))
    return y + 30 + 2
end

-- The other addon a row is about: its folder (the whole suite for a module), else its shown name.
local function CardOf(row)
    local folder = row.folder or row.offFolder
    if type(folder) == "string" then return Root(folder) end
    return nil, tostring(row.them or "?")
end

-- Lays the rows out: one card per other addon (the ones with open questions first), the automatic hand-overs
-- last. `keep` (after a click) keeps every row and card where it was when the window opened and keeps the
-- scroll position, so nothing jumps away under the mouse; a fresh open sorts again.
function C:Refresh(keep)
    local f = self:Create()
    for _, w in pairs(f.pool) do
        w:Hide()
        if w.label and w.label.SetWordWrap then w.label:SetWordWrap(true) end
    end
    Unmark(f)
    local rowCache = {}
    local ask, chosen, auto = self:Collect(rowCache)
    local cards, byKey = {}, {}
    local function card(folder, name)
        local key = folder or ("name:" .. name)
        local c = byKey[key]
        if not c then
            c = { key = key, folder = folder, name = name, items = {}, open = 0, notUs = 0 }
            byKey[key] = c
            cards[#cards + 1] = c
        end
        return c
    end
    local whole = {}
    for _, w in ipairs(self:WholeAddons(rowCache)) do
        whole[w.folder] = w
        card(w.folder)
    end
    local n = 0
    for _, list in ipairs({ ask, chosen }) do
        for _, item in ipairs(list) do
            n = n + 1
            item.n = n
            local folder, name = CardOf(item.row)
            local c = card(folder, name)
            -- the rows' own name for that addon, when they use its plain one
            if folder and not SHORT[folder] and item.row.folder == folder then c.name = c.name or tostring(item.row.them or folder) end
            c.items[#c.items + 1] = item
            if item.row.choice == nil then c.open = c.open + 1 end
            if item.row.choice ~= "us" then c.notUs = c.notUs + 1 end
        end
    end
    for _, c in ipairs(cards) do c.name = c.name or ShortName(c.folder) end
    local order = keep and self.order or {}
    table.sort(cards, function(a, b)
        local oa, ob = order[a.key] or math.huge, order[b.key] or math.huge
        if oa ~= ob then return oa < ob end
        -- open questions first, then shared jobs, then addons that only can be turned off
        local ra = a.open > 0 and 0 or #a.items > 0 and 1 or 2
        local rb = b.open > 0 and 0 or #b.items > 0 and 1 or 2
        if ra ~= rb then return ra < rb end
        return a.name < b.name
    end)
    self.order = self.order and keep and self.order or {}

    local quiet = #ask + #chosen + #auto == 0
    local y, hi, ri, ei = quiet and 30 or 0, 0, 0, 0 -- "nothing is done twice" stands above the cards
    f.padLines, f.padSections = {}, 0
    for at, c in ipairs(cards) do
        self.order[c.key] = self.order[c.key] or at
        table.sort(c.items, function(a, b)
            local oa, ob = order[a.key] or math.huge, order[b.key] or math.huge
            if oa ~= ob then return oa < ob end
            local ca, cb = a.row.choice == nil and 0 or 1, b.row.choice == nil and 0 or 1
            if ca ~= cb then return ca < cb end
            return a.n < b.n
        end)
        local w = c.folder and whole[c.folder]
        local onAll
        local third = false
        for _, item in ipairs(c.items) do third = third or item.row.third end
        if #c.items >= 2 and c.notUs > 0 and not third then
            local items = c.items
            onAll = function() self:ChooseAllOurs(items) end
        end
        hi = hi + 1
        y = Header(f, hi, y, {
            title = c.name, count = c.open > 0 and string.format(T("waiting"), c.open) or nil, onAll = onAll,
            toggle = w and { off = w.off, click = function() self:SetWholeAddon(w.folder, w.off) end } or nil,
        })
        local head = f.pool["h" .. hi]
        local forAll = onAll and head.all or nil
        f.padSections = f.padSections + 1
        if w then
            head.pad = { head = true, section = f.padSections, all = forAll }
            f.padLines[#f.padLines + 1] = head
        end
        for i, item in ipairs(c.items) do
            self.order[item.key] = self.order[item.key] or i
            ri = ri + 1
            y = ChoiceRow(self, f, ri, y, item, true)
            local r = f.pool["r" .. ri]
            r.pad = { choice = true, section = f.padSections, all = forAll }
            f.padLines[#f.padLines + 1] = r
        end
        if #c.items == 0 then
            ei = ei + 1
            y = EmptyRow(f, ei, y)
        end
        y = y + 12
    end
    if not f.empty then
        f.empty = Text(f.body, "GameFontHighlight", STYLE.dim)
        f.empty:SetPoint("TOPLEFT", 0, -6)
        f.empty:SetText(T("none"))
    end
    f.empty:SetShown(quiet)
    if #auto > 0 then
        hi = hi + 1
        y = Header(f, hi, y, { title = T("auto") })
        f.padSections = f.padSections + 1
        for k, item in ipairs(auto) do
            ri = ri + 1
            y = AutoRow(f, ri, y, item, k % 2 == 1)
            local r = f.pool["r" .. ri]
            r.pad = { section = f.padSections }
            f.padLines[#f.padLines + 1] = r
        end
        y = y + 12
    end
    if y > 0 then y = y - 12 end
    f.body:SetHeight(math.max(y, 36))
    local content = math.max(y, 36)

    -- The window fits its list, up to a limit; the list scrolls past it.
    local head = PAD + f.title:GetStringHeight() + 6 + f.sub:GetStringHeight() + 14
    f.scroll:ClearAllPoints()
    f.scroll:SetPoint("TOPLEFT", PAD, -head)
    f.scroll:SetPoint("BOTTOMRIGHT", -PAD, FOOT + 10)
    local screen = UIParent and UIParent:GetHeight() or 0
    local scale = (MonraScale and MonraScale.Get and MonraScale.Get()) or (f.GetScale and f:GetScale()) or 1
    if scale > 0 then screen = screen / scale end -- against unshrunk target scale to avoid height/scale oscillation
    local room = screen > 0 and (screen - head - FOOT - 10 - 60) or MAXVIEW
    f.viewHeight = math.min(content, MAXVIEW, math.max(120, room))
    f._resizing = true
    f:SetHeight(head + f.viewHeight + 10 + FOOT)
    f._resizing = nil
    if MonraScale and MonraScale.Update then MonraScale.Update(f) end
    ScrollTo(f, keep and f.scroll:GetVerticalScroll() or 0)

    local reload = self.needReload and true or false
    f.reload:SetShown(reload)
    f.reloadNote:SetShown(reload)
    if f.gamepadNav then f.gamepadNav.Refresh() end
    return #ask, #chosen, #auto
end

function C:Open()
    if not CreateFrame then return end
    self:Refresh()
    self.frame:Show()
end

function C:Toggle()
    if self.frame and self.frame:IsShown() then self.frame:Hide() else self:Open() end
end

---------------------------------------------------------------------------
-- Login: one chat line for all addons, and the window when a new question waits
---------------------------------------------------------------------------

function C:Command()
    for _, p in ipairs(self.providers) do
        if type(p.command) == "string" then return p.command end
    end
    return "/eb conflicts"
end

local function Chat(text)
    if not DEFAULT_CHAT_FRAME then return end
    DEFAULT_CHAT_FRAME:AddMessage("|c" .. Hex(STYLE.accent) .. T("title") .. ":|r " .. text)
end

-- Marks the open questions as told in chat this session; true when one of them was not yet.
local function TellOnce(center, ask)
    center.told = center.told or {}
    local news = false
    for _, item in ipairs(ask) do
        if not center.told[item.key] then
            center.told[item.key] = true
            news = true
        end
    end
    return news
end

function C:Announce()
    local notes = {}
    for _, p in ipairs(self.providers) do
        if type(p.NewNotes) == "function" then
            local ok, list = pcall(p.NewNotes)
            Told(ok, list)
            if ok and type(list) == "table" then
                for _, n in ipairs(list) do notes[#notes + 1] = tostring(n) end
            end
        end
    end
    local ask = self:Collect()
    -- New: never shown, or not open at the last login (a conflict that went away and came back). The first login
    -- with this list counts every open question as new.
    local store = self:Store()
    local last = type(store.openNow) == "table" and store.openNow or nil
    local now, unasked = {}, 0
    for _, item in ipairs(ask) do
        if item.row.choice == nil then
            now[item.key] = true
            if not item.row.asked or not (last and last[item.key]) then unasked = unasked + 1 end
        end
    end
    store.openNow = now
    if #notes > 0 then
        local text = table.concat(notes, " ")
        if #ask > 0 then
            text = text .. " " .. string.format(T("chatAsk"), #ask)
            TellOnce(self, ask)
        end
        Chat(string.format(T("chat"), text, self:Command()))
    end
    return unasked
end

-- True while a provider wants the login line and question held back.
function C:Busy()
    for _, p in ipairs(self.providers) do
        if type(p.Busy) == "function" then
            local ok, busy = pcall(p.Busy)
            if ok and busy then return true end
        end
    end
    return false
end

-- Picks whose addon should be off but still runs: turned off again, once per character. Before MINOR 4 the addon
-- was named by the character's name, which the game's AddOns list ignores, so those picks never took effect.
function C:RepairPicks()
    local store = self:Store()
    if store.picksFixed then return 0 end
    store.picksFixed = true
    local fixed = 0
    local _, chosen = self:Collect()
    for _, item in ipairs(chosen) do
        local row = item.row
        local folder = (row.choice == "us" and row.offFolder) or (row.choice == "them" and row.ourFolder) or nil
        if folder and AddonLoaded(folder) and not self.pendingOff[folder] and self:SetAddonOn(folder, false) then
            fixed = fixed + 1
        end
    end
    return fixed
end

-- With the Gamepad interface a window nobody asked for would take the controller's buttons: a line in chat
-- instead, once per question (the recheck comes back every few seconds).
function C:OpenUnasked()
    local pad = _G.MonraGamepad
    if not (pad and pad.IsGamepadStyle and pad.IsGamepadStyle()) then return self:Open() end
    local ask = self:Collect()
    local line = TellOnce(self, ask) and string.format(T("chatAsk"), #ask)
        -- (a pick put right at login waits for a reload, and no question says so)
        or #ask == 0 and self.needReload and T("reloadNote")
    if line then Chat(string.format(T("chat"), line, self:Command())) end
end

-- Looks for new questions now: the login line in chat for new notes, the window for a new question (an open window
-- just shows the new rows). Held back in combat and while a provider is busy.
function C:Recheck()
    if not self.ready then return end
    if InCombatLockdown and InCombatLockdown() then
        self.waitCombat = true
        return
    end
    if self:Busy() then return end
    local unasked = self:Announce()
    if self.frame and self.frame:IsShown() then
        self:Refresh(true)
    elseif unasked > 0 then
        self:OpenUnasked()
    end
end

-- A recheck a moment later: a burst of addons loading or settings changing asks once.
function C:RecheckSoon(delay)
    if self.recheckQueued then return end
    if not (C_Timer and C_Timer.After) then return self:Recheck() end
    self.recheckQueued = true
    C_Timer.After(delay or 2, function()
        local center = _G.MonraConflictCenter
        if type(center) ~= "table" then return end
        center.recheckQueued = false
        center:Recheck()
    end)
end

local RECHECK_EVERY = 10   -- seconds, out of combat: settings changed in another addon's options show up too

function C:OnLogin()
    if self.loginDone then return end
    self.loginDone = true
    local function run()
        if InCombatLockdown and InCombatLockdown() then
            self.waitCombat = true
            return
        end
        if self:Busy() then
            if C_Timer and C_Timer.After then C_Timer.After(5, run) end
            return
        end
        self.ready = true
        local fixed = self:RepairPicks()
        local unasked = self:Announce()
        if unasked > 0 or fixed > 0 then self:OpenUnasked() end
        if not self.ticker and C_Timer and C_Timer.NewTicker then
            self.ticker = C_Timer.NewTicker(RECHECK_EVERY, function()
                local center = _G.MonraConflictCenter
                if type(center) == "table" and center.Recheck then center:Recheck() end
            end)
        end
    end
    self.runLogin = run -- again when combat held it back
    if C_Timer and C_Timer.After then C_Timer.After(6, run) else run() end
end

-- The newest copy sets the events and handler, also on a frame an older copy made.
if not C.events and CreateFrame then C.events = CreateFrame("Frame") end
if C.events then
    C.events:RegisterEvent("PLAYER_LOGIN")
    C.events:RegisterEvent("PLAYER_REGEN_ENABLED")
    C.events:RegisterEvent("ADDON_LOADED")
    -- Looks the center up again on every event: a newer copy loaded later takes over these calls.
    C.events:SetScript("OnEvent", function(_, event)
        local center = _G.MonraConflictCenter
        if type(center) ~= "table" then return end
        if event == "PLAYER_LOGIN" then
            center:OnLogin()
        elseif event == "ADDON_LOADED" then
            -- an addon loaded during play (on demand): its conflicts may be new
            if center.ready and center.RecheckSoon then center:RecheckSoon(2) end
        elseif center.waitCombat then
            center.waitCombat = false
            if center.ready and center.Recheck then
                center:Recheck()
            elseif center.runLogin then
                center.runLogin()
            end
        end
    end)
end
