-- =====================================================================
--  Multiplayer 176  -  versão ajustada do Quetzal-Online.lua (OneLostGamer)
--  Compatível com Pokemon Quetzal 0.9.1 (mesmos endereços do original).
--
--  O que mudou em relação ao original:
--    * até 4 jogadores: todos entram no ANFITRIÃO (ele repassa as mensagens);
--    * a janela "Multiplayer 176" mostra um painel com os jogadores, a situação de cada um,
--      próximo passo, eventos e backup, em português (BR) ou inglês (veja Language);
--    * autosave (a cada 5 min) e backup (a cada 20 min): salvam o estado do jogo numa pasta
--      "Multiplayer 176" na Área de Trabalho, para não perder progresso se o jogo travar.
--
--  Como usar:
--    1. Carregue o script no mGBA (Tools > Scripting > File > Load script).
--    2. Configure SEM editar o arquivo: no campo de texto da janela de scripting (embaixo,
--       com o botão Executar) digite, por exemplo:   ip "26.233.231.123"   modo "host"
--       jogadores(4)   e depois   conectar()   (o painel mostra o menu com todos os comandos).
--       As opções ficam salvas em "Multiplayer 176.cfg", dentro da pasta "Multiplayer 176" que o
--       script cria na sua Área de Trabalho (junto com os backups).
--    3. Todos entram em START > MPLAYER e escolhem a mesma quantidade (2P/3P/4P).
--    4. O anfitrião vê "aperte A para começar". Aperta A e pronto.
--  (Se preferir, as opções iniciais também podem ser editadas aqui embaixo.)
--
--  Todos precisam usar ESTE mesmo arquivo (a rede mudou: protocolo 2).
--  Não use junto o GBA-PK.lua nem a janela multiplayer do mGBA.
-- =====================================================================

-- "auto" = tenta entrar no IPAddress; se ninguém estiver hospedando lá, VOCÊ vira o anfitrião.
--          (por isso o anfitrião precisa carregar o script ANTES dos outros)
-- "host" = sempre hospeda.   "join" = sempre entra.
local Mode = "auto"

-- Só para quem entra: IP do anfitrião (Radmin: o IP 26.x.x.x dele; túnel: o nome do túnel).
local IPAddress = "26.233.231.123"
local Port = 2655

-- Só o ANFITRIÃO usa: quantos jogadores na sessão (2, 3 ou 4), contando com ele.
local Players = 2

-- Idioma do que aparece na janela do script:  "pt" = Português (Brasil)   "en" = English
local Language = "pt"

-- Visual da janela:  "fancy" = molduras e símbolos   "plain" = só caracteres simples (se aparecer quadradinho)
local Style = "fancy"

-- Seu nome na lista de jogadores. Vazio = usa o nome do seu treinador no jogo.
local PlayerName = ""

-- Senha da sala. Vazio = sem senha. Quem entra precisa usar a mesma senha do anfitrião.
-- (Ela só afasta curiosos: não é criptografada na rede.)
local Password = ""

-- Autosave: a cada quantos minutos salvar o estado do jogo (0 desliga) e quantas cópias manter.
-- Quando você precisar voltar, é o ponto mais recente (no máximo ~5 min de progresso perdido).
local QuickMinutes = 5
local QuickKeep = 3

-- Backup: cópias mais espaçadas, para voltar mais no tempo (0 desliga).
local BackupMinutes = 20
local BackupKeep = 5

-- Pasta onde ficam a configuração e os backups. Vazio = cria "Multiplayer 176" na Área de Trabalho.
-- Para usar outra pasta, escreva o caminho completo, por exemplo "D:/Jogos/Multiplayer 176".
local DataFolder = ""

-- ---------------------------------------------------------------------
-- Configuração salva pelos comandos do menu: "Multiplayer 176.cfg" (na pasta de dados, veja DataFolder).
-- O que estiver nele vale mais do que os valores acima.
local function scriptDirPath()
	if script and script.dir then return script.dir end
	local ok, src = pcall(function() return debug.getinfo(1, "S").source end)
	if ok and type(src) == "string" and string.sub(src, 1, 1) == "@" then
		local d = string.match(string.sub(src, 2), "^(.*)[/\\][^/\\]*$")
		if d then return d end
	end
	return "."
end
-- ---- pasta de dados: Área de Trabalho > Multiplayer 176 (config + backups) ----
local IS_WINDOWS = (package and package.config and string.sub(package.config, 1, 1) == "\\") or false

local function dirExists(p)
	local ok, _, code = os.rename(p, p)
	return ok == true or code == 13
end

local function ensureDir(p)
	if dirExists(p) then return true end
	pcall(function()
		if IS_WINDOWS then os.execute('mkdir "' .. string.gsub(p, "/", "\\") .. '" >nul 2>nul')
		else os.execute('mkdir -p "' .. p .. '" 2>/dev/null') end
	end)
	return dirExists(p)
end

local function findDesktop()
	local cand = {}
	local function add(p) if p then cand[#cand + 1] = p end end
	local home = os.getenv("USERPROFILE") or os.getenv("HOME")
	local od = os.getenv("OneDrive") or os.getenv("OneDriveConsumer")
	local ptUtf8, ptAnsi = "Área de Trabalho", "\193rea de Trabalho"   -- nome em português (UTF-8 e Windows-1252)
	if od then add(od .. "/Desktop"); add(od .. "/" .. ptUtf8); add(od .. "/" .. ptAnsi) end
	if home then
		add(home .. "/Desktop"); add(home .. "/" .. ptUtf8); add(home .. "/" .. ptAnsi)
		add(home .. "/OneDrive/Desktop"); add(home .. "/OneDrive/" .. ptUtf8); add(home .. "/OneDrive/" .. ptAnsi)
	end
	for _, p in ipairs(cand) do if dirExists(p) then return p end end
	return nil
end

local DATA_DIR, BACKUP_DIR, dataDirFallback
do
	local ok, base = pcall(function()
		if DataFolder ~= "" then return DataFolder end
		local desk = findDesktop()
		return desk and (desk .. "/Multiplayer 176") or nil
	end)
	if not ok then base = nil end
	if base and ensureDir(base .. "/Backups") then
		DATA_DIR, BACKUP_DIR = base, base .. "/Backups"
	elseif base and ensureDir(base) then
		DATA_DIR, BACKUP_DIR = base, base
	else
		DATA_DIR = scriptDirPath(); BACKUP_DIR = DATA_DIR; dataDirFallback = true   -- não deu: usa a pasta do script
	end
end

local CFG_FILE = DATA_DIR .. "/Multiplayer 176.cfg"
local OLD_CFG = scriptDirPath() .. "/Multiplayer 176.cfg"       -- onde versões antigas guardavam
local cfgExists = false

local function validHost(v)
	return type(v) == "string" and #v >= 1 and #v <= 253 and string.match(v, "^[%w%.%-]+$") ~= nil
end

local function saveCfg()
	local ok = pcall(function()
		local f = io.open(CFG_FILE, "w")
		if not f then error("sem permissão") end
		f:write("mode=" .. Mode .. "\n", "ip=" .. IPAddress .. "\n", "port=" .. Port .. "\n",
			"players=" .. Players .. "\n", "name=" .. PlayerName .. "\n", "language=" .. Language .. "\n",
			"style=" .. Style .. "\n", "quick_min=" .. string.format("%g", QuickMinutes) .. "\n",
			"backup_min=" .. string.format("%g", BackupMinutes) .. "\n",
			"password=" .. Password .. "\n")
		f:close()
	end)
	if ok then cfgExists = true end
	return ok
end

local function loadCfg()
	local ok, text = pcall(function()
		for _, path in ipairs({CFG_FILE, OLD_CFG}) do
			local f = io.open(path, "r")
			if f then
				local t = f:read("a")
				f:close()
				return t
			end
		end
		return nil
	end)
	if not ok or type(text) ~= "string" then return end
	cfgExists = true
	for line in string.gmatch(text, "[^\r\n]+") do
		local k, v = string.match(line, "^%s*([%w_]+)%s*=%s*(.-)%s*$")
		if k then
			k = string.lower(k)
			local num = tonumber(v)
			if k == "mode" and (v == "host" or v == "join" or v == "auto") then Mode = v
			elseif k == "ip" and validHost(v) then IPAddress = v
			elseif k == "port" and num and num >= 1 and num <= 65535 then Port = math.floor(num)
			elseif k == "players" and num and num >= 2 and num <= 4 then Players = math.floor(num)
			elseif k == "name" then PlayerName = v
			elseif k == "password" then Password = string.sub(v, 1, 40)
			elseif k == "language" and (v == "pt" or v == "en") then Language = v
			elseif k == "style" and (v == "fancy" or v == "plain") then Style = v
			elseif k == "quick_min" and num and num >= 0 then QuickMinutes = num
			elseif k == "backup_min" and num and num >= 0 then BackupMinutes = num end
		end
	end
end
loadCfg()

-- ---------------------------------------------------------------------
-- Endereços do Quetzal 0.9.1 (do original). Não edite.
local GL = 0x3003510                       -- gLink
local SENDQ, SENDPOS, SENDCNT = GL + 0x18, GL + 0x338, GL + 0x339
local RECVQ, RECVPOS, RECVCNT = GL + 0x33C, GL + 0xFBC, GL + 0xFBD
local CAP = 50
local WATCHDOG = 0x3000d8c
local HS_COUNT = 0x3000d93
local CB2 = 0x3002664
local CB2_OVERWORLD = 0x80c2989
local ST_HANDSHAKE, ST_INIT_TIMER, ST_CONNECTED = 2, 3, 4
local STATE_MSG = 0xBEBE

-- Dois remendos mínimos no código do jogo (só na memória do emulador, nunca no arquivo da ROM).
-- No segundo, o número do jogador (0 = anfitrião, 1..3 = quem entra) é escolhido na hora.
local PATCHES = {
	{at = 0xd4e4, expect = {0x6801, 0x200C, 0x4001}, host = {0x2108, 0x46C0, 0x46C0}, join = {0x210C, 0x46C0, 0x46C0}},
	{at = 0xc1ca, expect = {0x4803, 0x6800, 0x0680, 0x0F80}, host = {0x2000, 0x46C0, 0x46C0, 0x46C0}, join = {0x2001, 0x46C0, 0x46C0, 0x46C0}, idword = true},
}

-- ---------------------------------------------------------------------
local PROTOCOL = 4
local Console = console:createBuffer("Multiplayer 176")
local function note(text) console:log("[Multiplayer 176] " .. text) end

-- ---------------------------------------------------------------- textos (idiomas)
local STR = {
pt = {
	subtitle = "co-op do Quetzal pela internet",
	lbl_mode = "Modo", lbl_conn = "Conexão", lbl_sess = "Sessão", lbl_backup = "Backup",
	lbl_players = "JOGADORES", lbl_events = "EVENTOS", lbl_warn = "ALERTA",
	mode_host = "Host — sala de %d jogadores", mode_join = "Entrando em %s:%d",
	conn_off = "Desligado", conn_hosting = "Hospedando na porta %d",
	conn_host_fail = "Não consegui hospedar na porta %d (outro mGBA já hospedando?)",
	conn_joining = "Conectando em %s:%d ...", conn_joined = "Conectado ao host (%s:%d)",
	conn_joined_id = "Conectado ao host — você é o jogador %d de %d",
	conn_retry = "%s:%d não responde — confira IP/porta (nova tentativa em 30 s)",
	conn_lost = "Desconectado (%s)",
	lbl_folder = "Pasta", lbl_ip = "Seu IP", ip_found = "%s (Radmin)", ip_found_host = "%s (Radmin) — passe este IP aos amigos",
	ip_none = "não detectado — veja no Radmin ou use o ipconfig",
	menu_title = "CONFIGURAÇÃO (digite abaixo e clique em Executar)",
	menu_hint = "Para configurar, digite  menu()  no campo de texto aqui embaixo.",
	cmd_mode = "host, join ou auto", cmd_ip = "IP do anfitrião", cmd_port = "porta da sala",
	cmd_players = "2 a 4 (vale para o host)", cmd_name = "seu nome na lista (vazio = do jogo)",
	cmd_lang = "pt ou en", cmd_backup = "minutos entre backups (0 desliga)",
	cmd_connect = "aplica as mudanças e reconecta", cmd_menu = "mostra ou esconde este menu",
	cfg_saved = "Salvo: %s = %s. Digite conectar() para aplicar.", cfg_saved_now = "Salvo: %s = %s.",
	cfg_bad_mode = 'Use: modo "host", modo "join" ou modo "auto".',
	cfg_bad_ip = 'IP inválido. Exemplo: ip "26.233.231.123"',
	cfg_bad_port = "Porta inválida (1 a 65535). Exemplo: porta(2655)",
	cfg_bad_players = "Use um número de 2 a 4. Exemplo: jogadores(4)",
	cfg_bad_lang = 'Use: idioma "pt" ou idioma "en".',
	cfg_bad_backup = "Use um número de minutos (0 desliga). Exemplo: backup(5)",
	cfg_busy = "Há uma sessão em andamento. Saia do MPLAYER antes de reconectar.",
	cfg_applied = "Reconectado com as novas opções.", cfg_disabled = "O script está desligado (veja o erro acima).",
	cfg_nosave = "Não consegui salvar o arquivo de configuração (pasta sem permissão?). Vale só até fechar o mGBA.",
	lbl_ping = "Ping", ping_none = "—", ping_to_host = "~%d ms até o host", ping_host_avg = "média ~%d ms · pior ~%d ms (%s)",
	ping_row = "~%d ms", lbl_chat = "CHAT",
	cmd_password = "senha da sala (vazio = sem senha)", cmd_kick = "tira o jogador N da sala (host)",
	cmd_chat = "manda uma mensagem aos outros",
	cfg_pw_set = "Senha da sala definida.", cfg_pw_cleared = "Senha removida: a sala está aberta.",
	cfg_pw_retry = "Senha salva. Tentando entrar de novo...", cfg_bad_password = "Senha inválida (sem caracteres de controle, até 40).",
	cfg_kick_host_only = "Só o host pode expulsar jogadores.", cfg_kick_none = "Não há jogador com esse número. Exemplo: expulsar(2)",
	cfg_chat_offline = "Você precisa estar conectado para falar.", cfg_chat_flood = "Calma! Espere um instante antes da próxima mensagem.",
	cfg_chat_empty = 'Escreva a mensagem entre aspas. Exemplo: falar "oi"',
	conn_rej_1 = 'Senha errada — digite  senha "..."  e tente de novo', conn_rej_2 = "Você foi expulso da sala pelo host",
	conn_rej_3 = "A sala está cheia (nova tentativa em 10 s)", conn_rej_4 = "O host usa outra versão do script",
	ev_bad_pw = "Tentativa de entrar com senha errada", ev_kicked = "%s foi expulso", ev_kicked_you = "Você foi expulso pelo host",
	ev_rejected_pw = "O host recusou: senha errada", ev_rejected_full = "O host recusou: sala cheia",
	ev_rejected_ver = "O host recusou: versão diferente", ev_ver_rejected = "Recusei alguém com versão diferente do script",
	sess_idle = "Aguardando", sess_last_end = "última sessão: %s",
	sess_waiting_players = "Aguardando jogadores entrarem (%d de %d)",
	sess_waiting_accept = "Esperando os outros aceitarem o MPLAYER",
	sess_ready_host = "Todos prontos — aperte A no jogo", sess_ready_join = "Todos prontos — esperando o host apertar A",
	sess_running = "CO-OP ATIVO há %s", sess_left = "Um jogador saiu da sessão",
	end_closed = "link fechado", end_ended = "sessão encerrada", end_left = "um jogador saiu", end_reset = "jogo reiniciado",
	bk_off = "desligado", bk_every = "a cada %s min", bk_none = "nenhum ainda", bk_last = "último %s",
	bk_next = "próximo em ~%d min", bk_quick = "autosave", bk_backup = "backup", bk_before = "antes da sessão",
	bk_failed = "FALHOU (%s)", lbl_autosave = "Autosave",
	cmd_autosave = "minutos entre autosaves (0 desliga)",
	warn_folder = "Não consegui criar a pasta na Área de Trabalho. Config e backups ficam na pasta do script.",
	w_menu = "menu", w_save = "no save", w_waiting = "esperando jogadores", w_ready = "pronto",
	w_allready_host = "todos prontos — aperte A", w_allready_join = "todos prontos — esperando o host", w_session = "em sessão",
	tag_you = "(você)", tag_empty = "(vazio)", connecting = "conectando...", generic_player = "Jogador %d",
	warn_version = "Versão diferente! O outro usa o protocolo %d e você o %d. Usem o mesmo arquivo.",
	warn_same_save = "Mesmo Trainer ID de outro jogador. No mesmo PC, cada janela precisa do seu próprio .sav!",
	ev_joined = "%s entrou", ev_left = "%s saiu", ev_host_connected = "Conectado ao host",
	ev_conn_lost = "Conexão perdida: %s", ev_full = "Alguém tentou entrar, mas a sala está cheia",
	ev_session_start = "Sessão co-op iniciada", ev_session_end = "Sessão encerrada (%s)",
	ev_backup = "Backup salvo (%s)", ev_backup_fail = "Backup falhou",
	rom_notq = "Isto não é o Pokémon Quetzal (%s). Script desligado.",
	rom_version = "Versão do Quetzal não suportada (o código do link é diferente). Script desligado.",
},
en = {
	subtitle = "Quetzal co-op over the internet",
	lbl_mode = "Mode", lbl_conn = "Connection", lbl_sess = "Session", lbl_backup = "Backup",
	lbl_players = "PLAYERS", lbl_events = "EVENTS", lbl_warn = "WARNING",
	mode_host = "Host — room for %d players", mode_join = "Joining %s:%d",
	conn_off = "Off", conn_hosting = "Hosting on port %d",
	conn_host_fail = "Could not host on port %d (another mGBA already hosting?)",
	conn_joining = "Connecting to %s:%d ...", conn_joined = "Connected to host (%s:%d)",
	conn_joined_id = "Connected to host — you are player %d of %d",
	conn_retry = "%s:%d not answering — check IP/port (retrying in 30 s)",
	conn_lost = "Disconnected (%s)",
	lbl_folder = "Folder", lbl_ip = "Your IP", ip_found = "%s (Radmin)", ip_found_host = "%s (Radmin) — give this IP to your friends",
	ip_none = "not detected — check Radmin or use ipconfig",
	menu_title = "SETTINGS (type below and click Run)",
	menu_hint = "To configure, type  menu()  in the text field below.",
	cmd_mode = "host, join or auto", cmd_ip = "host's IP", cmd_port = "room port",
	cmd_players = "2 to 4 (host only)", cmd_name = "your name in the list (empty = from game)",
	cmd_lang = "pt or en", cmd_backup = "minutes between backups (0 = off)",
	cmd_connect = "applies the changes and reconnects", cmd_menu = "show or hide this menu",
	cfg_saved = "Saved: %s = %s. Type connect() to apply.", cfg_saved_now = "Saved: %s = %s.",
	cfg_bad_mode = 'Use: mode "host", mode "join" or mode "auto".',
	cfg_bad_ip = 'Invalid IP. Example: ip "26.233.231.123"',
	cfg_bad_port = "Invalid port (1 to 65535). Example: port(2655)",
	cfg_bad_players = "Use a number from 2 to 4. Example: players(4)",
	cfg_bad_lang = 'Use: language "pt" or language "en".',
	cfg_bad_backup = "Use a number of minutes (0 = off). Example: backup(5)",
	cfg_busy = "A session is running. Leave MPLAYER before reconnecting.",
	cfg_applied = "Reconnected with the new settings.", cfg_disabled = "The script is disabled (see the error above).",
	cfg_nosave = "Could not save the settings file (folder not writable?). It only lasts until mGBA closes.",
	lbl_ping = "Ping", ping_none = "—", ping_to_host = "~%d ms to the host", ping_host_avg = "avg ~%d ms · worst ~%d ms (%s)",
	ping_row = "~%d ms", lbl_chat = "CHAT",
	cmd_password = "room password (empty = none)", cmd_kick = "removes player N from the room (host)",
	cmd_chat = "sends a message to the others",
	cfg_pw_set = "Room password set.", cfg_pw_cleared = "Password removed: the room is open.",
	cfg_pw_retry = "Password saved. Trying to join again...", cfg_bad_password = "Invalid password (no control characters, up to 40).",
	cfg_kick_host_only = "Only the host can kick players.", cfg_kick_none = "No player with that number. Example: kick(2)",
	cfg_chat_offline = "You must be connected to chat.", cfg_chat_flood = "Easy! Wait a moment before the next message.",
	cfg_chat_empty = 'Write the message in quotes. Example: chat "hi"',
	conn_rej_1 = 'Wrong password — type  password "..."  and try again', conn_rej_2 = "You were kicked from the room by the host",
	conn_rej_3 = "The room is full (retrying in 10 s)", conn_rej_4 = "The host uses a different script version",
	ev_bad_pw = "Someone tried to join with a wrong password", ev_kicked = "%s was kicked", ev_kicked_you = "You were kicked by the host",
	ev_rejected_pw = "The host refused: wrong password", ev_rejected_full = "The host refused: room full",
	ev_rejected_ver = "The host refused: different version", ev_ver_rejected = "Refused someone using a different script version",
	sess_idle = "Idle", sess_last_end = "last session: %s",
	sess_waiting_players = "Waiting for players to join (%d of %d)",
	sess_waiting_accept = "Waiting for the others to accept MPLAYER",
	sess_ready_host = "Everyone ready — press A in game", sess_ready_join = "Everyone ready — waiting for the host to press A",
	sess_running = "CO-OP RUNNING for %s", sess_left = "A player left the session",
	end_closed = "link closed", end_ended = "session ended", end_left = "a player left", end_reset = "game reset",
	bk_off = "off", bk_every = "every %s min", bk_none = "none yet", bk_last = "last %s",
	bk_next = "next in ~%d min", bk_quick = "autosave", bk_backup = "backup", bk_before = "before session",
	bk_failed = "FAILED (%s)", lbl_autosave = "Autosave",
	cmd_autosave = "minutes between autosaves (0 = off)",
	warn_folder = "Could not create the folder on the Desktop. Settings and backups stay in the script folder.",
	w_menu = "menu", w_save = "in save", w_waiting = "waiting for players", w_ready = "ready",
	w_allready_host = "all ready — press A", w_allready_join = "all ready — waiting for host", w_session = "in session",
	tag_you = "(you)", tag_empty = "(empty)", connecting = "connecting...", generic_player = "Player %d",
	warn_version = "Version mismatch! The other player uses protocol %d and you use %d. Use the same file.",
	warn_same_save = "Same Trainer ID as another player. On one PC, each window needs its own .sav!",
	ev_joined = "%s joined", ev_left = "%s left", ev_host_connected = "Connected to host",
	ev_conn_lost = "Connection lost: %s", ev_full = "Someone tried to join, but the room is full",
	ev_session_start = "Co-op session started", ev_session_end = "Session ended (%s)",
	ev_backup = "Backup saved (%s)", ev_backup_fail = "Backup failed",
	rom_notq = "This is not Pokémon Quetzal (%s). Script disabled.",
	rom_version = "Unsupported Quetzal version (link code differs). Script disabled.",
},
}
local LANG
local function applyLang()
	LANG = (string.lower(string.sub(tostring(Language), 1, 2)) == "en") and "en" or "pt"
end
applyLang()
local function tr(key, ...)
	local f = STR[LANG][key] or STR.en[key] or key
	if select("#", ...) > 0 then return string.format(f, ...) end
	return f
end

local GLYPH
local function applyStyle()
	if string.lower(tostring(Style)) == "plain" then
		GLYPH = {tl = "+", tr = "+", bl = "+", br = "+", h = "=", v = "|", hl = "-", on = "*", off = "o", arrow = ">", sep = " - "}
	else
		GLYPH = {tl = "╔", tr = "╗", bl = "╚", br = "╝", h = "═", v = "║", hl = "─", on = "●", off = "○", arrow = "►", sep = " · "}
	end
end
applyStyle()

-- ---------------------------------------------------------------- estado da interface
local ui = {
	mode = nil, conn = {"conn_off"}, warns = {}, events = {},
	lastEnd = nil, romError = nil, sessStart = nil, localIP = nil, showMenu = false, cfgMsg = nil, chat = {},
	saves = {}, backupFail = nil, dirty = true,
}
local function setConn(...) ui.conn = {...}; ui.dirty = true end
local function warn(key, ...)
	for _, w in ipairs(ui.warns) do if w[1] == key then return end end
	ui.warns[#ui.warns + 1] = {key, ...}
	ui.dirty = true
end
local function event(key, ...)
	local e = {time = os.date("%H:%M"), key = key, args = {...}}
	ui.events[#ui.events + 1] = e
	if #ui.events > 4 then table.remove(ui.events, 1) end
	ui.dirty = true
	console:log("[Multiplayer 176] " .. e.time .. "  " .. tr(key, ...))
end

local role = nil
local server = nil
local enabled = false
local n = 0
local phase = "idle"
local patched = nil
local sawOverworld = true
local partnerAway = 0
local cableLost = false
local lastSentState = -1
local lastSelfState = nil
local sameSaveWarned = false
local goReceived = false

local myId = nil                -- 0 = anfitrião; quem entra recebe 1..3 do anfitrião
local sessionCount = 2          -- quantos jogadores na sessão
local links = {}                -- links[id] = {sock=, buf=}   (anfitrião: 1..3, quem entra: [0] = anfitrião)
local outq = {}                 -- outq[id] = {pedaços a enviar neste quadro}
local peers = {}                -- peers[id] = {state=, q={}, last=, tid=}
local needCompact = false
local nameDue = true
local myHasSave = false        -- o seu jogo já carregou um save?
local joinRetryAt = 0
local pending = {}               -- conexões novas que ainda não mandaram a senha (host)
local joinBlocked = nil          -- "pw" ou "kicked": não tenta entrar sozinho até você mudar algo
local myPing = nil               -- meu ping até o host, em quadros (quem entra)
local chatLast = -1000

local function peer(id)
	local p = peers[id]
	if not p then p = {state = 0, q = {}, last = nil, tid = nil}; peers[id] = p end
	return p
end
local function linkCount() local c = 0; for _ in pairs(links) do c = c + 1 end return c end
local function sendTo(id, s)
	if links[id] then
		local t = outq[id]
		if not t then t = {}; outq[id] = t end
		t[#t + 1] = s
	end
end
local function sendAll(s, except)
	for id in pairs(links) do if id ~= except then sendTo(id, s) end end
end
local function sessionIds()      -- os outros jogadores da sessão
	local t = {}
	for id = 0, sessionCount - 1 do if id ~= myId then t[#t + 1] = id end end
	return t
end
local function clearQueues()
	for _, P in pairs(peers) do P.q = {}; P.last = nil end
end
local function allPeers(minState)
	for _, id in ipairs(sessionIds()) do
		if peer(id).state < minState then return false end
	end
	return true
end
local function allLinksUp()
	if myId == nil then return false end
	if role == "host" then return linkCount() == sessionCount - 1 end
	return links[0] ~= nil
end

-- ---------------------------------------------------------------- ROM / remendos
local function romCheck()
	local code, title = "", ""
	pcall(function() code = emu:getGameCode() end)
	pcall(function() title = string.gsub(emu:getGameTitle(), "%z", "") end)
	if code ~= "AGB-BPEE" or title ~= "PKM QUETZAL" then
		return false, "rom_notq", tostring(title)
	end
	local rom = emu.memory.cart0
	for _, p in ipairs(PATCHES) do
		for i, v in ipairs(p.expect) do
			if rom:read16(p.at + (i - 1) * 2) ~= v then
				return false, "rom_version"
			end
		end
	end
	return true
end

local function writePatches()
	local rom = emu.memory.cart0
	for _, p in ipairs(PATCHES) do
		local words = (role == "host") and p.host or p.join
		if role ~= "host" and p.idword then
			words = {0x2000 | (myId or 1), p.join[2], p.join[3], p.join[4]}
		end
		for i, v in ipairs(words) do rom:write16(p.at + (i - 1) * 2, v) end
	end
end

local function setPatches(on)
	local rom = emu.memory.cart0
	if on and not patched then
		writePatches()
		patched = true
	elseif not on and patched then
		for _, p in ipairs(PATCHES) do
			for i, v in ipairs(p.expect) do rom:write16(p.at + (i - 1) * 2, v) end
		end
		patched = nil
	end
end

-- ---------------------------------------------------------------- backup automático
local quickDue, backupDue = false, false

local function slotFor(minutes, keep)
	local interval = math.max(1, math.floor(minutes * 60))
	return (os.time() // interval) % math.max(1, math.floor(keep)) + 1
end

-- kind: "quick" (autosave), "backup" ou "before" (logo antes de uma sessão co-op)
local function doBackup(kind)
	local file
	if kind == "quick" then file = "Autosave-" .. slotFor(QuickMinutes, QuickKeep) .. ".ss1"
	elseif kind == "backup" then file = "Backup-" .. slotFor(BackupMinutes, BackupKeep) .. ".ss1"
	else file = "Antes-da-sessao.ss1" end
	local path = BACKUP_DIR .. "/" .. file
	local ok, res = pcall(function() return emu:saveStateFile(path) end)
	if ok and res then
		ui.saves[kind] = os.date("%H:%M")
		ui.backupFail = nil
		if kind ~= "quick" then event("ev_backup", tr("bk_" .. kind)) else ui.dirty = true end   -- autosave não enche a lista de eventos
		note("backup: " .. path)
		return true
	end
	ui.backupFail = tostring(ok and "mGBA" or res)
	event("ev_backup_fail")
	note("could not save backup to " .. path)
	return false
end

-- ---------------------------------------------------------------- seu IP do Radmin
-- Lê o "ipconfig" do Windows e pega o IPv4 que começa com 26. (rede do Radmin VPN).
-- Funciona em qualquer idioma do Windows. Se o mGBA não permitir, só não mostra o IP.
local function detectRadminIP()
	local ok, out = pcall(function()
		local f = io.popen("ipconfig 2>nul")
		if not f then return nil end
		local text = f:read("a")
		f:close()
		return text
	end)
	if not ok or type(out) ~= "string" then return nil end
	for line in string.gmatch(out, "[^\r\n]+") do
		if string.find(line, "IPv4", 1, true) then
			local ip = string.match(line, "(%d+%.%d+%.%d+%.%d+)")
			if ip and string.sub(ip, 1, 3) == "26." then return ip end
		end
	end
	return nil
end

-- ---------------------------------------------------------------- nomes
local function cleanName(s)
	s = string.gsub(s, "[%c|]", "")
	if utf8.len(s) == nil then s = string.gsub(s, "[\128-\255]", "") end
	s = string.gsub(s, "^%s+", "")
	s = string.gsub(s, "%s+$", "")
	local cut = utf8.offset(s, 17)                 -- no máximo 16 caracteres
	if cut then s = string.sub(s, 1, cut - 1) end
	return s
end

-- nome do treinador no jogo (SaveBlock2, 8 bytes na tabela de caracteres da 3ª geração)
local function gameTrainerName()
	local sb2 = emu:read32(0x30055c0)
	if sb2 < 0x2000000 or sb2 >= 0x2040000 then return nil end
	local out = {}
	for i = 0, 7 do
		local c = emu:read8(sb2 + i)
		if c == 0xFF then break end
		local ch
		if c == 0 then ch = " "
		elseif c >= 0xA1 and c <= 0xAA then ch = string.char(48 + c - 0xA1)
		elseif c == 0xAB then ch = "!"
		elseif c == 0xAC then ch = "?"
		elseif c == 0xAD then ch = "."
		elseif c == 0xAE then ch = "-"
		elseif c >= 0xBB and c <= 0xD4 then ch = string.char(65 + c - 0xBB)
		elseif c >= 0xD5 and c <= 0xEE then ch = string.char(97 + c - 0xD5)
		else ch = "?" end
		out[#out + 1] = ch
	end
	local name = cleanName(table.concat(out))
	if name == "" then return nil end
	return name
end

local function currentName()
	if PlayerName ~= "" then
		local c = cleanName(PlayerName)
		if c ~= "" then return c end
	end
	return gameTrainerName() or ("Jogador " .. ((myId or 0) + 1))
end

-- ---------------------------------------------------------------- rede
local function showPartners() ui.dirty = true end

local function flushOut()
	for id, t in pairs(outq) do
		if #t > 0 then
			local data = table.concat(t)
			outq[id] = {}
			local l = links[id]
			if l then
				local ok, err = l.sock:send(data)
				if not ok and err then note("falha ao enviar: " .. tostring(err)) end
			end
		end
	end
end

local function dropLink(id, why)
	local l = links[id]
	local wasKick = l and l.kicking
	if l then pcall(function() l.sock:close() end) end
	local who = (peers[id] and peers[id].name) or tr("generic_player", id + 1)
	links[id] = nil; outq[id] = nil; peers[id] = nil
	if role == "join" then
		myId = nil; peers = {}; goReceived = false
		joinRetryAt = n + 120
		setConn("conn_lost", why)
		event("ev_conn_lost", why)
	else
		event(wasKick and "ev_kicked" or "ev_left", who)
		needCompact = true
		sendAll("R")                                   -- os outros refazem a lista de nomes
		showPartners()
	end
end

-- fecha uma conexão sem mensagens (usado em expulsão e recusa)
local function closeLink(id)
	local l = links[id]
	if l then pcall(function() l.sock:close() end) end
	links[id] = nil; outq[id] = nil; peers[id] = nil
end

-- Anfitrião: depois que alguém sai, renumera quem ficou para os números ficarem 1,2,3 sem buracos.
local function compactIds()
	needCompact = false
	local ids = {}
	for id in pairs(links) do ids[#ids + 1] = id end
	table.sort(ids)
	local nl, np, no, changed = {}, {}, {}, {}
	for i, id in ipairs(ids) do
		nl[i] = links[id]; np[i] = peers[id] or {state = 0, q = {}}; no[i] = outq[id] or {}
		if i ~= id then changed[#changed + 1] = i end
	end
	links, peers, outq = nl, np, no
	clearQueues()
	for _, i in ipairs(changed) do sendTo(i, "I" .. string.char(i) .. string.char(Players)) end
	sendAll("R")
	nameDue = true
	showPartners()
end

local function startHosting()
	role = "host"; myId = 0; sessionCount = Players
	server = socket.bind(nil, Port)
	if not server then
		setConn("conn_host_fail", Port)
		enabled = false
		return
	end
	server:listen()
	setConn("conn_hosting", Port)
end

local function tryJoin()
	local c = socket.tcp()
	local t0 = os.time()
	local ok = c:connect(IPAddress, Port)
	if not ok and os.time() - t0 >= 3 then
		joinRetryAt = n + 60 * 30
		setConn("conn_retry", IPAddress, Port)
	else
		joinRetryAt = n + 120
	end
	if ok then
		role = "join"
		links = {[0] = {sock = c, buf = ""}}
		outq = {}
		local pw = string.sub(Password, 1, 40)
		sendTo(0, "V" .. string.char(PROTOCOL) .. "P" .. string.char(#pw) .. pw)
		setConn("conn_joined", IPAddress, Port)
		event("ev_host_connected")
		return true
	end
	pcall(function() c:close() end)
	return false
end

local function msFrames(f) return math.floor(f * 1000 / 60 + 0.5) end

local function cleanChat(text)
	text = string.gsub(text, "%c", " ")
	text = string.gsub(text, "^%s+", "")
	text = string.gsub(text, "%s+$", "")
	if utf8.len(text) == nil then text = string.gsub(text, "[\128-\255]", "") end
	local cut = utf8.offset(text, 81)                    -- no máximo 80 caracteres
	if cut then text = string.sub(text, 1, cut - 1) end
	while #text > 200 do                                 -- e no máximo 200 bytes
		local c2 = utf8.offset(text, -1)
		text = string.sub(text, 1, (c2 or #text) - 1)
	end
	return text
end

local function nameOf(who)
	return (peers[who] and peers[who].name) or tr("generic_player", who + 1)
end

local function addChat(name, text)
	ui.chat[#ui.chat + 1] = {time = os.date("%H:%M"), name = name, text = text}
	if #ui.chat > 5 then table.remove(ui.chat, 1) end
	ui.dirty = true
	console:log("[Multiplayer 176] " .. name .. ": " .. text)
end

local function handleMessages(id, l)
	if l.kicking then l.buf = ""; return end
	local b = l.buf
	while #b > 0 do
		local t = string.sub(b, 1, 1)
		if t == "C" then
			if #b < 18 then break end
			local who = string.byte(b, 2)
			local cmd = {string.unpack("<I2I2I2I2I2I2I2I2", b, 3)}
			cmd[9] = nil
			if phase == "idle" then
				-- sem sessão: é resto de uma sessão antiga, descarta
			elseif role == "host" then
				if who == id then
					peer(id).q[#peer(id).q + 1] = cmd
					sendAll(string.sub(b, 1, 18), id)       -- repassa aos outros
				end
			elseif who ~= myId and who <= 3 then
				peer(who).q[#peer(who).q + 1] = cmd
			end
			b = string.sub(b, 19)
		elseif t == "S" then
			if #b < 3 then break end
			local who, raw = string.byte(b, 2), string.byte(b, 3)
			local st, hs = raw & 0x7F, (raw & 0x80) ~= 0
			if role == "host" then
				if who == id then
					peer(id).state = st; peer(id).hasSave = hs
					sendAll(string.sub(b, 1, 3), id)
				end
			elseif who ~= myId and who <= 3 then
				peer(who).state = st; peer(who).hasSave = hs
			end
			b = string.sub(b, 4)
		elseif t == "T" then
			if #b < 6 then break end
			local who = string.byte(b, 2)
			if role == "host" then
				if who == id then peer(id).tid = string.sub(b, 3, 6); sendAll(string.sub(b, 1, 6), id) end
			elseif who ~= myId and who <= 3 then
				peer(who).tid = string.sub(b, 3, 6)
			end
			b = string.sub(b, 7)
		elseif t == "N" then
			if #b < 3 then break end
			local who, len = string.byte(b, 2), string.byte(b, 3)
			if #b < 3 + len then break end
			local nm = cleanName(string.sub(b, 4, 3 + len))
			if role == "host" then
				if who == id then peer(id).name = nm; sendAll(string.sub(b, 1, 3 + len), id) end
			elseif who ~= myId and who <= 3 then
				peer(who).name = nm
			end
			b = string.sub(b, 4 + len)
		elseif t == "P" then                              -- senha (só vale na entrada; aqui é ignorada)
			if #b < 2 then break end
			local len = string.byte(b, 2)
			if #b < 2 + len then break end
			b = string.sub(b, 3 + len)
		elseif t == "X" then                              -- o host recusou ou expulsou você
			if #b < 2 then break end
			local code = string.byte(b, 2)
			if role == "join" then
				closeLink(0)
				myId = nil; peers = {}; goReceived = false; myPing = nil
				joinRetryAt = n + 600
				if code == 1 then joinBlocked = "pw"; event("ev_rejected_pw")
				elseif code == 2 then joinBlocked = "kicked"; event("ev_kicked_you")
				elseif code == 3 then event("ev_rejected_full")
				else event("ev_rejected_ver") end
				setConn("conn_rej_" .. code)
				return
			end
			b = string.sub(b, 3)
		elseif t == "?" then                              -- ping do host: responde na hora
			if #b < 2 then break end
			if role == "join" then sendTo(0, "!" .. string.sub(b, 2, 2)) end
			b = string.sub(b, 3)
		elseif t == "!" then                              -- resposta do ping
			if #b < 2 then break end
			if role == "host" and l.psent then
				local seq = string.byte(b, 2)
				local t0 = l.psent[seq]
				if t0 then
					l.psent[seq] = nil
					local P = peer(id)
					P.hist = P.hist or {}
					P.hist[#P.hist + 1] = n - t0
					if #P.hist > 8 then table.remove(P.hist, 1) end
					local sum = 0
					for _, v in ipairs(P.hist) do sum = sum + v end
					P.ping = math.floor(sum / #P.hist + 0.5)
				end
			end
			b = string.sub(b, 3)
		elseif t == "Q" then                              -- ping de cada jogador até o host
			if #b < 3 then break end
			if role == "join" then
				local who, frames = string.byte(b, 2), string.byte(b, 3)
				if who == myId then myPing = frames; peer(0).ping = frames else peer(who).ping = frames end
			end
			b = string.sub(b, 4)
		elseif t == "M" then                              -- chat
			if #b < 3 then break end
			local who, len = string.byte(b, 2), string.byte(b, 3)
			if #b < 3 + len then break end
			local text = cleanChat(string.sub(b, 4, 3 + len))
			if role == "host" then
				if who == id and text ~= "" and n - (l.lastChat or -1000) >= 10 then
					l.lastChat = n
					addChat(nameOf(who), text)
					sendAll(string.sub(b, 1, 3 + len), id)
				end
			elseif who ~= myId and who <= 3 and text ~= "" then
				addChat(nameOf(who), text)
			end
			b = string.sub(b, 4 + len)
		elseif t == "R" then
			if role == "join" then
				for pid in pairs(peers) do if pid ~= 0 then peers[pid] = nil end end
				nameDue = true
			end
			b = string.sub(b, 2)
		elseif t == "V" then
			if #b < 2 then break end
			local v = string.byte(b, 2)
			if v ~= PROTOCOL then
				warn("warn_version", v, PROTOCOL)
			end
			b = string.sub(b, 3)
		elseif t == "I" then
			if #b < 3 then break end
			if role == "join" then
				myId = string.byte(b, 2)
				sessionCount = string.byte(b, 3)
				clearQueues()
				nameDue = true
				if patched then writePatches() end          -- número de jogador mudou
				setConn("conn_joined_id", myId + 1, sessionCount)
			end
			b = string.sub(b, 4)
		elseif t == "G" then
			if #b < 2 then break end
			if role == "join" then
				if phase == "handshake" then goReceived = true end   -- "G" velho de outra sessão é ignorado
				peer(0).state = ST_CONNECTED
			end
			b = string.sub(b, 3)
		else
			b = string.sub(b, 2)
		end
	end
	l.buf = b
end

-- Anfitrião: conexões novas ficam "pendentes" até mandarem a versão e a senha certas.
local function rejectPending(p, code)
	pcall(function() p.sock:send("X" .. string.char(code)) end)
	p.reject = true
	p.closeAt = n + 30                                  -- dá tempo do aviso chegar antes de fechar
end

local function admitPending(p)
	local id = 1
	while links[id] do id = id + 1 end
	links[id] = {sock = p.sock, buf = p.buf, psent = {}}
	peers[id] = {state = 0, q = {}}
	sendTo(id, "I" .. string.char(id) .. string.char(Players))
	event("ev_joined", tr("generic_player", id + 1))
	nameDue = true
	showPartners()
end

local function processPending()
	local keep = {}
	for _, p in ipairs(pending) do
		local drop = false
		if p.reject then
			if n >= p.closeAt then pcall(function() p.sock:close() end); drop = true end
		else
			while true do
				local has, herr = p.sock:hasdata()
				if herr then drop = true; break end
				if not has then break end
				local d = p.sock:receive(4096)
				if not d then drop = true; break end
				p.buf = p.buf .. d
			end
			local b = p.buf
			while not drop and not p.reject and #b > 0 do
				local t = string.sub(b, 1, 1)
				if t == "V" then
					if #b < 2 then break end
					p.ver = string.byte(b, 2)
					b = string.sub(b, 3)
				elseif t == "P" then
					if #b < 2 then break end
					local len = string.byte(b, 2)
					if #b < 2 + len then break end
					local pw = string.sub(b, 3, 2 + len)
					b = string.sub(b, 3 + len)
					if p.ver ~= PROTOCOL then
						rejectPending(p, 4); event("ev_ver_rejected")
					elseif linkCount() >= sessionCount - 1 then
						rejectPending(p, 3); event("ev_full")
					elseif Password ~= "" and pw ~= Password then
						rejectPending(p, 1); event("ev_bad_pw")
					else
						p.buf = b
						admitPending(p)
						drop = true                      -- já virou um jogador de verdade
					end
				else
					b = string.sub(b, 2)
				end
			end
			if not drop then p.buf = b end
			if not drop and not p.reject and n - p.born > 600 then
				pcall(function() p.sock:close() end); drop = true   -- 10 s sem se identificar
			end
		end
		if not drop then keep[#keep + 1] = p end
	end
	pending = keep
end

local function finishKick(id)
	local who = (peers[id] and peers[id].name) or tr("generic_player", id + 1)
	closeLink(id)
	needCompact = true
	sendAll("R")
	event("ev_kicked", who)
	showPartners()
end

local function pollNet()
	if role == "host" and server then
		while server:hasdata() do
			local c = server:accept()
			if not c then break end
			pending[#pending + 1] = {sock = c, buf = "", born = n}
			pcall(function() c:send("V" .. string.char(PROTOCOL)) end)
		end
		processPending()
		local kick = {}
		for id, l in pairs(links) do if l.kicking and n >= l.kicking then kick[#kick + 1] = id end end
		for _, id in ipairs(kick) do finishKick(id) end
		if n % 60 == 0 then                              -- ping de cada jogador (1x por segundo)
			for id, l in pairs(links) do
				l.pseq = ((l.pseq or 0) + 1) % 200
				l.psent = l.psent or {}
				l.psent[l.pseq] = n
				sendTo(id, "?" .. string.char(l.pseq))
			end
		end
		if n % 120 == 30 then                            -- e conta para todos o ping de cada um
			for id in pairs(links) do
				local P = peers[id]
				if P and P.ping then sendAll("Q" .. string.char(id) .. string.char(math.min(255, P.ping))) end
			end
		end
		if needCompact and phase == "idle" then compactIds() end
	elseif role == "join" and not links[0] and n >= joinRetryAt and not joinBlocked then
		if tryJoin() then phase = "idle" end
	end
	local ids = {}
	for id in pairs(links) do ids[#ids + 1] = id end
	for _, id in ipairs(ids) do
		local l = links[id]
		if l then
			local dead = false
			while true do
				local has, herr = l.sock:hasdata()
				if herr then dropLink(id, tostring(herr)); dead = true; break end
				if not has then break end
				local d, err = l.sock:receive(4096)
				if not d then dropLink(id, tostring(err)); dead = true; break end
				l.buf = l.buf .. d
			end
			if not dead then handleMessages(id, l) end
		end
	end
end

-- ---------------------------------------------------------------- emulação do cabo
local function fakeHandshake()
	local master = (role == "host")
	emu:write8(WATCHDOG, 0)
	if emu:read8(GL + 1) ~= ST_HANDSHAKE then return end
	emu:write8(GL + 0, master and 8 or 0)
	emu:write8(GL + 2, myId)
	emu:write8(GL + 3, sessionCount)
	for i = 0, 3 do emu:write16(GL + 4 + i * 2, i < sessionCount and 0xB9A0 or 0xFFFF) end
	emu:write8(GL + 0xF, 1)
	emu:write8(HS_COUNT, sessionCount)
	emu:write8(WATCHDOG, 0)
end

local function keepHealthy()
	emu:write8(GL + 0x10, 0); emu:write8(GL + 0x11, 0); emu:write8(GL + 0x12, 0); emu:write8(GL + 0x13, 0)
	if emu:read8(GL) ~= 0 then emu:write8(GL + 0xD, 9) else emu:write8(GL + 0xD, 0) end
	emu:write8(WATCHDOG, 0)
end

local function relayFrame()
	local localId = myId
	local spos, scnt = emu:read8(SENDPOS), emu:read8(SENDCNT)
	local outgoing = {}
	for k = 0, scnt - 1 do
		local slot = (spos + k) % CAP
		local cmd = {}
		for j = 0, 7 do cmd[j + 1] = emu:read16(SENDQ + (j * CAP + slot) * 2) end
		outgoing[#outgoing + 1] = cmd
		if cmd[1] == STATE_MSG then lastSelfState = cmd end
	end
	emu:write8(SENDPOS, (spos + scnt) % CAP)
	emu:write8(SENDCNT, 0)
	if #outgoing > 0 then
		local parts = {}
		for _, cmd in ipairs(outgoing) do
			parts[#parts + 1] = "C" .. string.char(localId) .. string.pack("<I2I2I2I2I2I2I2I2", table.unpack(cmd))
		end
		sendAll(table.concat(parts))
	end

	local others = sessionIds()
	local rpos, rcnt = emu:read8(RECVPOS), emu:read8(RECVCNT)
	local function put(selfcmd, cmds)
		local slot = (rpos + rcnt) % CAP
		for j = 0, 7 do
			for p = 0, 3 do
				local c
				if p == localId then c = selfcmd else c = cmds[p] end
				emu:write16(RECVQ + ((p * 8 + j) * CAP + slot) * 2, c and c[j + 1] or 0)
			end
		end
		rcnt = rcnt + 1
	end
	-- controle de atraso, por jogador: as mensagens "estou aqui" só valem como a mais recente
	for _, id in ipairs(others) do
		local P = peer(id)
		if #P.q > 4 then
			local newest = nil
			for i = #P.q, 1, -1 do if P.q[i][1] == STATE_MSG then newest = i break end end
			local kept = {}
			for i, c in ipairs(P.q) do
				if c[1] ~= STATE_MSG or i == newest then kept[#kept + 1] = c end
			end
			P.q = kept
		end
	end
	local function pop(id)
		local P = peer(id)
		local c = table.remove(P.q, 1)
		if c then
			if c[1] == STATE_MSG then P.last = c end
		else
			c = P.last
		end
		return c
	end
	for _, cmd in ipairs(outgoing) do
		if rcnt >= CAP then break end
		local cmds = {}
		for _, id in ipairs(others) do cmds[id] = pop(id) end
		put(cmd, cmds)
	end
	local function anyQueued()
		for _, id in ipairs(others) do if #peer(id).q > 0 then return true end end
		return false
	end
	while anyQueued() and rcnt < 3 do
		local cmds = {}
		for _, id in ipairs(others) do cmds[id] = pop(id) end
		put(lastSelfState, cmds)
	end
	emu:write8(RECVCNT, rcnt)
	keepHealthy()
end

local function toIdle(why)
	local wasRunning = (phase == "connected")
	phase = "idle"; goReceived = false; partnerAway = 0; cableLost = false
	lastSelfState = nil
	for _, P in pairs(peers) do P.q = {}; P.last = nil end
	setPatches(false)
	ui.sessStart = nil
	ui.lastEnd = why
	if wasRunning then event("ev_session_end", tr(why)) end
	ui.dirty = true
end

local function myTrainerId()
	local sb2 = emu:read32(0x30055c0)
	if sb2 < 0x2000000 or sb2 >= 0x2040000 then return nil end
	return string.pack("<I4", emu:read32(sb2 + 0xA))
end

local function checkSameSave()
	if sameSaveWarned or not next(links) or not sawOverworld or myId == nil then return end
	local mine = myTrainerId()
	if not mine then return end
	if n % 120 == 0 then sendAll("T" .. string.char(myId) .. mine) end
	for id, P in pairs(peers) do
		if P.tid and P.tid == mine and mine ~= "\0\0\0\0" then
			sameSaveWarned = true
			warn("warn_same_save")
			return
		end
	end
end

local W = 64                                  -- largura interna do painel
local function pad(text, w)
	local len = utf8.len(text) or #text
	if len >= w then return text end
	return text .. string.rep(" ", w - len)
end
local function wrap(text, width)
	local out, cur = {}, ""
	for word in string.gmatch(text, "%S+") do
		local cand = (cur == "") and word or (cur .. " " .. word)
		if (utf8.len(cand) or #cand) > width and cur ~= "" then out[#out + 1] = cur; cur = word else cur = cand end
	end
	if cur ~= "" then out[#out + 1] = cur end
	return out
end
local function fmtTime(sec)
	local h, m, sc = sec // 3600, (sec % 3600) // 60, sec % 60
	if h > 0 then return string.format("%d:%02d:%02d", h, m, sc) end
	return string.format("%d:%02d", m, sc)
end

-- onde o jogador está: menu inicial, dentro do save, esperando os outros aceitarem o coop, ou em sessão
local function whereText(st, hasSave, allReady, isMe)
	if st >= ST_CONNECTED then return tr("w_session") end
	if st >= 1 then
		if allReady then
			if isMe then return tr(role == "host" and "w_allready_host" or "w_allready_join") end
			return tr("w_ready")
		end
		return tr("w_waiting")
	end
	return hasSave and tr("w_save") or tr("w_menu")
end

local function pingText(frames)
	return "  " .. tr("ping_row", msFrames(frames))
end

local lastScreen = ""
local function render()
	ui.dirty = false
	local lines = {}
	local function add(text) lines[#lines + 1] = text end
	local function box(text) add(GLYPH.v .. pad(text, W) .. GLYPH.v) end
	local function section(title) add(""); add(" " .. title) ; add(" " .. string.rep(GLYPH.hl, W - 2)) end

	add(GLYPH.tl .. string.rep(GLYPH.h, W) .. GLYPH.tr)
	box("  MULTIPLAYER 176" .. GLYPH.sep .. tr("subtitle"))
	add(GLYPH.bl .. string.rep(GLYPH.h, W) .. GLYPH.br)

	if ui.romError then
		add("")
		for _, l in ipairs(wrap(tr(table.unpack(ui.romError)), W - 2)) do add(" " .. l) end
	else
		local total = (role == "host") and Players or sessionCount
		local myState = emu:read8(GL + 1)
		local list = {}
		for id = 0, total - 1 do
			local P = peers[id]
			if id == myId then
				list[#list + 1] = {id = id, name = currentName(), st = myState, hs = myHasSave, up = true, me = true}
			else
				local up = (role == "host" and links[id] ~= nil)
					or (role == "join" and ((id == 0 and links[0] ~= nil) or (P ~= nil and P.name ~= nil)))
				list[#list + 1] = {id = id, name = P and P.name, st = P and P.state or 0, hs = P and P.hasSave, up = up,
					ping = P and P.ping}
			end
		end
		local allReady = myId ~= nil and allLinksUp() and myState >= 1 and allPeers(1)

		-- cabeçalho de status
		local mode = ui.mode and tr(table.unpack(ui.mode)) or ""
		add(string.format(" %s: %s", pad(tr("lbl_mode"), 11), mode))
		add(string.format(" %s: %s %s", pad(tr("lbl_conn"), 11), links[next(links) or -1] and GLYPH.on or GLYPH.off, tr(table.unpack(ui.conn))))
		add(string.format(" %s: %s", pad(tr("lbl_ip"), 11),
			ui.localIP and (GLYPH.on .. " " .. tr(role == "host" and "ip_found_host" or "ip_found", ui.localIP))
				or (GLYPH.off .. " " .. tr("ip_none"))))
		do
			local pdot, ptext = GLYPH.off, tr("ping_none")
			if role == "host" then
				local sum, cnt, worst, wname = 0, 0, -1, ""
				for _, p in ipairs(list) do
					if not p.me and p.up and p.ping then
						sum = sum + p.ping; cnt = cnt + 1
						if p.ping > worst then worst = p.ping; wname = p.name or "?" end
					end
				end
				if cnt > 0 then
					pdot = (msFrames(worst) <= 150) and GLYPH.on or GLYPH.off
					ptext = tr("ping_host_avg", msFrames(sum / cnt), msFrames(worst), wname)
				end
			elseif myPing then
				pdot = (msFrames(myPing) <= 150) and GLYPH.on or GLYPH.off
				ptext = tr("ping_to_host", msFrames(myPing))
			end
			add(string.format(" %s: %s %s", pad(tr("lbl_ping"), 11), pdot, ptext))
		end
		local dot, sessText = GLYPH.off, tr("sess_idle")
		if phase == "connected" then
			dot = GLYPH.on
			sessText = cableLost and tr("sess_left") or tr("sess_running", fmtTime(ui.sessStart and (os.time() - ui.sessStart) or 0))
		elseif role == "host" and linkCount() < Players - 1 then
			sessText = tr("sess_waiting_players", linkCount() + 1, Players)
		elseif myId ~= nil and myState >= 1 then
			sessText = allReady and tr(role == "host" and "sess_ready_host" or "sess_ready_join") or tr("sess_waiting_accept")
		elseif ui.lastEnd then
			sessText = tr("sess_idle") .. " (" .. tr("sess_last_end", tr(ui.lastEnd)) .. ")"
		end
		add(string.format(" %s: %s %s", pad(tr("lbl_sess"), 11), dot, sessText))
		local function saveRow(label, minutes, kind)
			local text
			if minutes <= 0 then
				text = GLYPH.off .. " " .. tr("bk_off")
			else
				local interval = math.max(1, math.floor(minutes * 3600))
				local mins = math.max(1, math.ceil((interval - (n % interval)) / 3600))
				local last = ui.saves[kind] and tr("bk_last", ui.saves[kind]) or tr("bk_none")
				text = (ui.backupFail and GLYPH.off or GLYPH.on) .. " " .. tr("bk_every", string.format("%g", minutes))
					.. GLYPH.sep .. last .. GLYPH.sep .. tr("bk_next", mins)
			end
			add(string.format(" %s: %s", pad(label, 11), text))
		end
		saveRow(tr("lbl_autosave"), QuickMinutes, "quick")
		saveRow(tr("lbl_backup"), BackupMinutes, "backup")
		if ui.backupFail then add("   " .. tr("bk_failed", ui.backupFail)) end
		do
			local dir = DATA_DIR
			if IS_WINDOWS then dir = (string.gsub(dir, "/", "\\")) end
			local room = W - 16
			if (utf8.len(dir) or #dir) > room then dir = "…" .. string.sub(dir, -(room - 1)) end
			add(string.format(" %s: %s", pad(tr("lbl_folder"), 11), dir))
		end

		-- jogadores
		local count = 0
		for _, p in ipairs(list) do if p.up then count = count + 1 end end
		section(string.format("%s (%d/%d)", tr("lbl_players"), count, total))
		if myId == nil then add(" ...") end
		for _, p in ipairs(list) do
			if not p.up then
				add(string.format(" %d   %s %s", p.id + 1, GLYPH.off, tr("tag_empty")))
			else
				local nm = p.name or tr("connecting")
				if p.id == 0 then nm = nm .. " (host)" elseif p.me then nm = nm .. " " .. tr("tag_you") end
				local pf = p.me and (role == "join" and myPing) or p.ping
				add(string.format(" %d %s %s %s %s%s", p.id + 1, p.me and GLYPH.arrow or " ", pad(nm, 24),
					p.st >= 1 and GLYPH.on or GLYPH.off, whereText(p.st, p.hs, allReady, p.me),
					pf and pingText(pf) or ""))
			end
		end

		-- chat
		if #ui.chat > 0 then
			section(tr("lbl_chat"))
			for _, c in ipairs(ui.chat) do
				local ls = wrap(string.format("%s %s: %s", c.time, c.name, c.text), W - 3)
				for i, l in ipairs(ls) do add((i == 1 and " " or "       ") .. l) end
			end
		end

		-- menu de configuração
		if ui.showMenu then
			section(tr("menu_title"))
			local en = (LANG == "en")
			local function q(v) return '"' .. tostring(v) .. '"' end
			local function cmd(text, desc) add(" " .. pad(text, 30) .. desc) end
			cmd((en and "mode " or "modo ") .. q(Mode), tr("cmd_mode"))
			cmd("ip " .. q(IPAddress), tr("cmd_ip"))
			cmd((en and "port(" or "porta(") .. Port .. ")", tr("cmd_port"))
			cmd((en and "players(" or "jogadores(") .. Players .. ")", tr("cmd_players"))
			cmd((en and "name " or "nome ") .. q(PlayerName), tr("cmd_name"))
			cmd((en and "language " or "idioma ") .. q(Language), tr("cmd_lang"))
			cmd((en and "password " or "senha ") .. q(Password ~= "" and "***" or ""), tr("cmd_password"))
			cmd((en and "kick(" or "expulsar(") .. "2)", tr("cmd_kick"))
			cmd((en and "chat " or "falar ") .. q(en and "hi" or "oi"), tr("cmd_chat"))
			cmd((en and "autosave(" or "autosalvar(") .. string.format("%g", QuickMinutes) .. ")", tr("cmd_autosave"))
			cmd("backup(" .. string.format("%g", BackupMinutes) .. ")", tr("cmd_backup"))
			cmd(en and "connect()" or "conectar()", tr("cmd_connect"))
			cmd("menu()", tr("cmd_menu"))
		end
		if ui.cfgMsg then
			if not ui.showMenu then add("") end
			for i, l in ipairs(wrap(tr(table.unpack(ui.cfgMsg)), W - 4)) do add((i == 1 and " » " or "   ") .. l) end
		elseif not ui.showMenu then
			add("")
			add(" " .. tr("menu_hint"))
		end

		-- avisos
		if #ui.warns > 0 then
			section(tr("lbl_warn"))
			for _, w in ipairs(ui.warns) do
				for i, l in ipairs(wrap(tr(table.unpack(w)), W - 4)) do add((i == 1 and " ! " or "   ") .. l) end
			end
		end
		-- eventos recentes
		if #ui.events > 0 then
			section(tr("lbl_events"))
			for i = #ui.events, 1, -1 do
				local e = ui.events[i]
				add(string.format(" %s  %s", e.time, tr(e.key, table.unpack(e.args))))
			end
		end
	end

	local sig = table.concat(lines, "\n")
	if sig == lastScreen then return end
	lastScreen = sig
	Console:clear()
	for i, text in ipairs(lines) do
		Console:moveCursor(0, i - 1)
		Console:print(text)
	end
end

local function safeRender()
	local ok, err = pcall(render)
	if not ok then ui.dirty = false; note("erro ao desenhar a tela / render error: " .. tostring(err)) end
end

local function frameLogic()
	n = n + 1
	pollNet()
	local state = emu:read8(GL + 1)
	if emu:read32(CB2) == CB2_OVERWORLD then sawOverworld = true end
	if myId ~= nil and next(links) then
		local wire = state | (myHasSave and 0x80 or 0)
		if n % 4 == 0 or wire ~= lastSentState then
			sendAll("S" .. string.char(myId) .. string.char(wire))
			lastSentState = wire
		end
	end
	checkSameSave()

	if myId ~= nil and next(links) and (nameDue or n % 120 == 7) then
		local nm = currentName()
		sendAll("N" .. string.char(myId) .. string.char(#nm) .. nm)
		nameDue = false
	end
	if n % 15 == 0 then myHasSave = gameTrainerName() ~= nil; ui.dirty = true end
	if ui.dirty or n % 60 == 0 then safeRender() end

	-- autosave e backup (só fora das transições do link)
	if QuickMinutes > 0 and n % math.max(1, math.floor(QuickMinutes * 3600)) == 0 then quickDue = true end
	if BackupMinutes > 0 and n % math.max(1, math.floor(BackupMinutes * 3600)) == 0 then backupDue = true end
	if (quickDue or backupDue) and (state == 0 or state >= ST_CONNECTED) then
		if backupDue then backupDue = false; doBackup("backup") end
		if quickDue then quickDue = false; doBackup("quick") end
	end

	if phase == "idle" then
		if sawOverworld and allLinksUp() and state >= 1 and state <= ST_HANDSHAKE and allPeers(1) then
			phase = "handshake"; clearQueues(); setPatches(true)
			if QuickMinutes > 0 or BackupMinutes > 0 then doBackup("before") end
			ui.dirty = true
		end
	elseif phase == "handshake" then
		if state == 0 or not allLinksUp() then toIdle("end_closed") return end
		if role == "host" and state == ST_HANDSHAKE and emu:read8(GL + 0xE) ~= 0 and allPeers(ST_HANDSHAKE) then
			emu:write8(GL + 1, ST_INIT_TIMER)
			emu:write16(GL + 4, 0x8FFF)
			keepHealthy()
		end
		if role == "host" and emu:read8(GL + 1) >= ST_INIT_TIMER then
			emu:write8(GL + 1, ST_CONNECTED)
			sendAll("G" .. string.char(sessionCount)); keepHealthy()
			phase = "connected"; ui.sessStart = os.time(); ui.showMenu = false; event("ev_session_start")
		elseif role == "join" and goReceived then
			emu:write8(GL + 1, ST_CONNECTED); emu:write16(GL + 4, 0x8FFF); keepHealthy()
			phase = "connected"; ui.sessStart = os.time(); ui.showMenu = false; event("ev_session_start")
		else
			fakeHandshake()
		end
	elseif phase == "connected" then
		if state == 0 then toIdle("end_ended") return end
		if not allLinksUp() then toIdle("end_left") return end
		if role == "host" and n % 8 == 0 then
			for id = 1, sessionCount - 1 do
				local s = peer(id).state
				if s >= 1 and s < ST_CONNECTED then sendTo(id, "G" .. string.char(sessionCount)) end
			end
		end
		local away = false
		for _, id in ipairs(sessionIds()) do if peer(id).state < ST_CONNECTED then away = true end end
		if away then partnerAway = partnerAway + 1 else partnerAway = 0 end
		if partnerAway > 90 then
			if not cableLost then cableLost = true; ui.dirty = true end
			return
		end
		relayFrame()
	end
end

local function onFrame()
	if not enabled then return end
	frameLogic()
	flushOut()
end

local function stopNetwork()
	if server then pcall(function() server:close() end); server = nil end
	for _, l in pairs(links) do pcall(function() l.sock:close() end) end
	for _, p in ipairs(pending) do pcall(function() p.sock:close() end) end
	pending, joinBlocked, myPing = {}, nil, nil
	links, outq, peers = {}, {}, {}
	role, myId = nil, nil
	needCompact, goReceived, partnerAway, cableLost = false, false, 0, false
	joinRetryAt, lastSentState, lastSelfState = 0, -1, nil
	phase = "idle"
	setPatches(false)
	ui.sessStart, ui.lastEnd, ui.warns = nil, nil, {}
	setConn("conn_off")
end

local function startNetwork()
	if Players < 2 then Players = 2 end
	if Players > 4 then Players = 4 end
	sessionCount = 2
	nameDue = true
	local m = string.lower(Mode)
	if m == "host" then
		startHosting()
	elseif m == "join" then
		role = "join"
		setConn("conn_joining", IPAddress, Port)
		tryJoin()
	elseif ui.localIP and IPAddress == ui.localIP then
		startHosting()                              -- o IP configurado é o seu: você é o anfitrião
	else
		if not tryJoin() then startHosting() end
	end
	if role == "host" then ui.mode = {"mode_host", Players} else ui.mode = {"mode_join", IPAddress, Port} end
end

local function start()
	Console:clear()
	local ok, why, arg = romCheck()
	if not ok then
		ui.romError = {why, arg}
		enabled = false
		safeRender()
		return
	end
	enabled = true
	ui.localIP = detectRadminIP()
	if not cfgExists then ui.showMenu = true end     -- primeira vez: já mostra o menu
	if dataDirFallback then warn("warn_folder") end
	startNetwork()
	safeRender()
end

-- ---------------------------------------------------------------- comandos do menu
-- Digite no campo de texto da janela de scripting (ex.:  ip "26.233.231.123"  ).
local function cfgMsg(key, ...)
	ui.cfgMsg = {key, ...}
	ui.dirty = true
	console:log("[Multiplayer 176] " .. tr(key, ...))
end
local function afterChange(label, value, needsConnect)
	if not saveCfg() then cfgMsg("cfg_nosave") return end
	cfgMsg(needsConnect and "cfg_saved" or "cfg_saved_now", label, tostring(value))
end

local function cmdMode(v)
	v = (type(v) == "string") and string.lower(v) or nil
	if v ~= "host" and v ~= "join" and v ~= "auto" then cfgMsg("cfg_bad_mode") return end
	Mode = v; afterChange("modo", v, true)
end
local function cmdIP(v)
	v = (type(v) == "string") and string.match(v, "^%s*(.-)%s*$") or nil
	if not validHost(v) then cfgMsg("cfg_bad_ip") return end
	IPAddress = v; afterChange("ip", v, true)
end
local function cmdPort(v)
	local n = tonumber(v)
	if not n or n < 1 or n > 65535 or n ~= math.floor(n) then cfgMsg("cfg_bad_port") return end
	Port = math.floor(n); afterChange("porta", Port, true)
end
local function cmdPlayers(v)
	local n = tonumber(v)
	if not n or n < 2 or n > 4 or n ~= math.floor(n) then cfgMsg("cfg_bad_players") return end
	Players = math.floor(n); afterChange("jogadores", Players, true)
end
local function cmdName(v)
	PlayerName = (type(v) == "string") and cleanName(v) or ""
	nameDue = true
	afterChange("nome", PlayerName, false)
end
local function cmdLang(v)
	v = (type(v) == "string") and string.lower(string.sub(v, 1, 2)) or nil
	if v ~= "pt" and v ~= "en" then cfgMsg("cfg_bad_lang") return end
	Language = v; applyLang(); afterChange("idioma", v, false)
end
local function cmdBackup(v)
	local n = tonumber(v)
	if not n or n < 0 then cfgMsg("cfg_bad_backup") return end
	BackupMinutes = n; afterChange("backup", string.format("%g", n), false)
end
local function cmdAutosave(v)
	local n = tonumber(v)
	if not n or n < 0 then cfgMsg("cfg_bad_backup") return end
	QuickMinutes = n; afterChange("autosave", string.format("%g", n), false)
end
local function cmdPassword(v)
	if type(v) ~= "string" then v = "" end
	v = string.sub(v, 1, 40)
	if string.find(v, "%c") then cfgMsg("cfg_bad_password") return end
	Password = v
	if not saveCfg() then cfgMsg("cfg_nosave") return end
	if role == "join" and not links[0] then
		joinBlocked = nil; joinRetryAt = 0
		cfgMsg("cfg_pw_retry")
	else
		cfgMsg(v == "" and "cfg_pw_cleared" or "cfg_pw_set")
	end
end
local function cmdKick(v)
	if role ~= "host" then cfgMsg("cfg_kick_host_only") return end
	local num = tonumber(v)
	local id = num and (math.floor(num) - 1)
	if not id or id < 1 or not links[id] then cfgMsg("cfg_kick_none") return end
	sendTo(id, "X" .. string.char(2))
	links[id].kicking = n + 30
	ui.cfgMsg = nil
	ui.dirty = true
end
local function cmdChat(v)
	if type(v) ~= "string" then cfgMsg("cfg_chat_empty") return end
	local text = cleanChat(v)
	if text == "" then cfgMsg("cfg_chat_empty") return end
	if myId == nil or not next(links) then cfgMsg("cfg_chat_offline") return end
	if n - chatLast < 20 then cfgMsg("cfg_chat_flood") return end
	chatLast = n
	sendAll("M" .. string.char(myId, #text) .. text)
	addChat(currentName(), text)
	ui.cfgMsg = nil
end
local function cmdMenu()
	ui.showMenu = not ui.showMenu
	ui.dirty = true
end
local function cmdConnect()
	if not enabled then cfgMsg("cfg_disabled") return end
	if phase ~= "idle" then cfgMsg("cfg_busy") return end
	stopNetwork()
	startNetwork()
	cfgMsg("cfg_applied")
end

-- Cada script do mGBA tem o seu próprio "mundo" de variáveis; para o campo de texto da janela
-- enxergar os comandos, eles são colocados na tabela global de verdade (_G).
do
	local G = _G
	local exports = {
		modo = cmdMode, mode = cmdMode, ip = cmdIP, porta = cmdPort, port = cmdPort,
		jogadores = cmdPlayers, players = cmdPlayers, nome = cmdName, name = cmdName,
		idioma = cmdLang, language = cmdLang, backup = cmdBackup,
		autosalvar = cmdAutosave, autosave = cmdAutosave,
		senha = cmdPassword, password = cmdPassword, expulsar = cmdKick, kick = cmdKick,
		falar = cmdChat, chat = cmdChat,
		conectar = cmdConnect, connect = cmdConnect, menu = cmdMenu,
	}
	for k, f in pairs(exports) do G[k] = f end
end

callbacks:add("frame", onFrame)
callbacks:add("reset", function() toIdle("end_reset") end)
callbacks:add("shutdown", function()
	setPatches(false)
	for _, l in pairs(links) do pcall(function() l.sock:close() end) end
end)
if emu then start() else callbacks:add("start", start) end
