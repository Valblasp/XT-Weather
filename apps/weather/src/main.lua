-- XT Weather: liquid-glass style forecast glance for the Xteink X4 Pro on XTOS Licorice.
-- Originally forked from touch-licorice-apps by Omer Faruk Inel; enhanced with Liquid Glass UI,
-- OTA updates, options menu, and expanded forecasts.
--
-- Layout: portrait (480x800) and landscape (800x480) are handled by the same state machine.
-- Data: Open-Meteo (free, no key) -> key=value cache file -> on-screen glance.

local X = require('wx')
local STALE_S = 60 * 60
local UA = 'XT Weather/1.6.2 (https://github.com/Valblasp/XT-Weather)'

local APP_VERSION = '1.6.2'
local UPDATE_URL = 'https://api.github.com/repos/Valblasp/XT-Weather/contents/version.json?ref=main'
local update_info = nil

-- Default city: Barcelona, Catalunya. Used until the user saves another place.
local cfg = { name = 'Barcelona, Catalunya', lat = 41.3874, lon = 2.1686, unit = 'C', lock = false, every = 60, recent = {}, sim = false }
local fc = nil                  -- parsed forecast cache (X.parse_cache)
local screen = 'main'           -- main | places | recent | qr
local places = {}
local status, busy_label, ERR = nil, nil, nil
local qr_img, qr_label = nil, nil
local last_header, tick_acc = '', 0
local try_quit   -- forward-declared; used by the update dialog

local function layout(gg)
  local w, h = kit.W or 480, kit.H or 800
  if gg and gg.size then
    local ok, sw, sh = pcall(function() return gg:size() end)
    if ok and type(sw) == 'number' and type(sh) == 'number' and sw > 0 and sh > 0 then
      w, h = sw, sh
    end
  end
  local is_land = (w > h)
  local bar_h = is_land and 50 or 66
  local bar_y = h - bar_h - 12
  return { w = w, h = h, is_land = is_land, bar_y = bar_y, bar_h = bar_h }
end

local L = layout()

local function now_sec()
  local ok, t = pcall(function() return ctx.clock:now() end)
  if ok and type(t) == 'table' and tonumber(t.epoch_sec) then return math.floor(tonumber(t.epoch_sec)) end
  return 0
end

local function hhmm(epoch)
  if not epoch then return '' end
  local ok, t = pcall(function() return ctx.clock:now() end)
  if not ok or type(t) ~= 'table' or not tonumber(t.hour) then return '' end
  local wall = tonumber(t.hour) * 3600 + (tonumber(t.minute) or 0) * 60 - (now_sec() - tonumber(epoch))
  wall = wall % 86400
  return string.format('%02d:%02d', wall // 3600, (wall % 3600) // 60)
end

local function clock_hhmm()
  local ok, t = pcall(function() return ctx.clock:now() end)
  if not ok or type(t) ~= 'table' then return '' end
  local h, m = tonumber(t.hour), tonumber(t.minute)
  if not h or not m then return '' end
  return string.format('%02d:%02d', h, m)
end

local function battery_pct()
  local ok, b = pcall(function() return ctx.device:battery() end)
  if ok and type(b) == 'table' and tonumber(b.percent) then return math.floor(tonumber(b.percent)) end
  return nil
end

------------------------------------------------------------------ storage

local function toast(msg)
  if not pcall(function() ctx.dialog:toast(tostring(msg)) end) then status = tostring(msg) end
end

local function encode_places(list)
  local out = {}
  for i, p in ipairs(list or {}) do
    if p and p.name and p.lat and p.lon then
      out[#out + 1] = table.concat({ tostring(p.name), tostring(p.lat), tostring(p.lon), tostring(p.where or '') }, '|')
    end
    if #out >= 8 then break end
  end
  return table.concat(out, ';;')
end

local function decode_places(s)
  local out = {}
  for part in tostring(s or ''):gmatch('([^;]+)') do
    local name, lat, lon, where = part:match('^(.-)|(.-)|(.-)|(.*)$')
    local la, lo = tonumber(lat), tonumber(lon)
    if name and name ~= '' and la and lo then out[#out + 1] = { name = name, lat = la, lon = lo, where = where or '' } end
  end
  return out
end

local function save_cfg()
  kit.write('settings.txt', 'name=' .. (cfg.name or '') .. '\nlat=' .. (cfg.lat or '') .. '\nlon=' .. (cfg.lon or '') ..
    '\nunit=' .. cfg.unit .. '\nlock=' .. tostring(cfg.lock == true) .. '\nevery=' .. tostring(cfg.every or 60) ..
    '\nrecent=' .. encode_places(cfg.recent) .. '\nsim=' .. tostring(cfg.sim == true))
end

local function push_recent(p)
  if not p or not p.name or not p.lat or not p.lon then return end
  local out = { { name = p.name, lat = p.lat, lon = p.lon, where = p.where or '' } }
  for _, it in ipairs(cfg.recent or {}) do
    if not (it.name == p.name and tonumber(it.lat) == tonumber(p.lat) and tonumber(it.lon) == tonumber(p.lon)) then
      out[#out + 1] = it
    end
    if #out >= 6 then break end
  end
  cfg.recent = out
end

local function load_cfg()
  local t = kit.kv(kit.read('settings.txt'))
  -- Keep the Barcelona defaults whenever there is no saved place yet.
  if t.name and t.name ~= '' then cfg.name = t.name end
  local lat, lon = tonumber(t.lat), tonumber(t.lon)
  if lat and lon then cfg.lat, cfg.lon = lat, lon end
  cfg.unit = t.unit == 'F' and 'F' or 'C'
  cfg.lock = (t.lock == 'true')
  cfg.every = tonumber(t.every) or 60
  cfg.recent = decode_places(t.recent)
  cfg.sim = (t.sim == 'true')
  fc = X.parse_cache(kit.read('forecast.txt'))
end

------------------------------------------------------------------ network

local function keep_wifi() pcall(function() ctx.net:keep_wifi(5 * 60 * 1000) end) end

local function friendly_net_error(e)
  local low = tostring(e or ''):lower()
  if low:find('offline', 1, true) or low:find('wifi', 1, true) or low:find('network', 1, true) then
    return 'Wi-Fi is off or unavailable'
  end
  if low:find('timeout', 1, true) or low:find('timed out', 1, true) then return 'Connection timed out' end
  if low:find('dns', 1, true) or low:find('resolve', 1, true) then return 'Could not reach server' end
  if low:find('refused', 1, true) then return 'Connection refused' end
  return kit.short(tostring(e or 'unknown error'), 40)
end

local pending = nil
local function resolve_url(base, loc)
  if type(loc) ~= 'string' or loc == '' then return nil end
  if loc:match('^https?://') then return loc end
  -- relative: resolve against base
  local scheme, host = base:match('^(https?://[^/]+)')
  if not scheme then return nil end
  if loc:sub(1, 1) == '/' then return scheme .. loc end
  local dir = base:match('^(.*/)')
  return (dir or scheme .. '/') .. loc
end

local function get(url, label, on_done, extra_headers, redirects)
  redirects = redirects or 0
  if pending then return end
  if redirects > 5 then on_done(nil, 'too many redirects'); return end
  keep_wifi()
  busy_label, pending = label, { since = kit.now_ms() }
  local job = pending
  local ok, err = pcall(function()
    local headers = { ['User-Agent'] = UA }
    if type(extra_headers) == 'table' then
      for k, v in pairs(extra_headers) do headers[k] = v end
    end
    ctx.net:request({ url = url, method = 'GET', headers = headers, timeout_ms = 30000 }, function(c, resp)
      if pending ~= job then return end
      pending, busy_label = nil, nil
      local okh, e = pcall(function()
        if type(resp) ~= 'table' then on_done(nil, 'no answer'); return end
        local code = tonumber(resp.status) or tonumber(resp.code)
        -- follow redirects
        if code and (code == 301 or code == 302 or code == 303 or code == 307 or code == 308) then
          local loc = nil
          if type(resp.headers) == 'table' then
            loc = resp.headers['Location'] or resp.headers['location'] or resp.headers['LOCATION']
          end
          if type(loc) == 'string' and loc ~= '' then
            local redir = resolve_url(url, loc)
            if redir then
              get(redir, label, on_done, extra_headers, redirects + 1)
              return
            end
          end
        end
        if type(resp.body) ~= 'string' then on_done(nil, 'no answer'); return end
        if code and code >= 400 then on_done(nil, 'HTTP ' .. code); return end
        local okj, data = pcall(function() return ctx.json:decode(resp.body) end)
        on_done(okj and type(data) == 'table' and data or nil, nil, resp.body)
      end)
      if not okh then status = 'Error: ' .. kit.short(tostring(e), 40) end
      kit.refresh()
    end)
  end)
  if not ok then pending, busy_label, status = nil, nil, 'Could not ask: ' .. kit.short(tostring(err), 30) end
end

local download_update  -- defined below; used by the update prompt

local function check_update(announce)
  get(UPDATE_URL, 'Checking update...', function(d, err, raw)
    if not d or type(d) ~= 'table' then
      if announce then status = 'Update check failed: ' .. friendly_net_error(err or 'no answer') end
      return
    end
    local remote_ver = tostring(d.version or '')
    if remote_ver ~= '' and remote_ver ~= APP_VERSION then
      local is_land = L and L.is_land
      local file_url = is_land and d.download_url_land or d.download_url
      local file_name = is_land and (d.filename_land or 'xtweatherland.xtapp') or (d.filename or 'xtweather.xtapp')
      local known = update_info ~= nil and update_info.version == remote_ver
      update_info = {
        version = remote_ver,
        url = file_url,
        filename = file_name,
        notes = tostring(d.notes or '')
      }
      status = 'New update v' .. remote_ver .. '! Tap Download'
      if not known then
        kit.show({
          title = 'Update v' .. remote_ver .. ' available',
          lines = { 'Download and apply v' .. remote_ver .. ' automatically?', 'Reopen XT Weather when it finishes.' },
          cancel = function() kit.close() end,
          rows = {
            { { 'Download', function() kit.close(); download_update() end, true } },
            { { 'Later', function() kit.close() end, true } }
          }
        })
      end
    else
      update_info = nil
      if announce then status = 'Up to date (v' .. APP_VERSION .. ')' end
    end
  end, { ['Accept'] = 'application/vnd.github.raw+json', ['Cache-Control'] = 'no-cache' })
end

local function refresh_forecast()
  if not cfg.lat then status = 'Choose a place first.'; return end
  get(X.forecast_url(cfg.lat, cfg.lon, cfg.unit), 'Getting the forecast...', function(d, err)
    if not d then status = 'Forecast failed: ' .. friendly_net_error(err); return end
    local text = X.cache_text(d, cfg.name, cfg.unit, now_sec())
    kit.write('forecast.txt', text)
    fc = X.parse_cache(text)
    status = nil
    toast('Forecast updated')
    check_update()   -- after a fresh forecast, also look for a new app version
  end)
end

local function choose_place(p)
  if not p then return end
  cfg.name, cfg.lat, cfg.lon = p.name, p.lat, p.lon
  push_recent(p)
  save_cfg()
  screen = 'main'
  refresh_forecast()
end

download_update = function()
  if not update_info or not update_info.url then return end
  local target_url = update_info.url
  local fname = update_info.filename
  local new_ver = update_info.version
  busy_label = 'Downloading update...'
  status = 'Downloading v' .. new_ver .. '...'
  kit.refresh()

  get(target_url, 'Downloading update...', function(d, err, raw_body)
    if not raw_body or #raw_body < 1000 then
      status = 'Download failed: ' .. friendly_net_error(err or 'empty')
      return
    end
    local okw = pcall(function()
      if ctx.files and ctx.files.write then
        ctx.files:write(fname, raw_body)
      else
        kit.write(fname, raw_body)
      end
    end)
    if okw then
      busy_label = nil
      status = nil
      -- Best-effort self-apply: place the package and code in both app folders.
      local dir = ((L and L.is_land) and '/sdcard/XTApps/xtweatherland/' or '/sdcard/XTApps/xtweather/')
      pcall(function()
        if ctx.files and ctx.files.write then
          ctx.files:write(dir .. 'app.xtapp', raw_body)
          ctx.files:write('/sdcard/XTApps/xtweather/app.xtapp', raw_body)
          ctx.files:write('/sdcard/XTApps/xtweatherland/app.xtapp', raw_body)
        end
      end)
      status = 'Applying update...'
      kit.refresh()
      get('https://raw.githubusercontent.com/Valblasp/XT-Weather/main/apps/weather/index.lua', 'Applying update...', function(d2, err2, idx_body)
        local auto_ok = false
        if idx_body and #idx_body > 1000 then
          auto_ok = pcall(function()
            if ctx.files and ctx.files.write then
              ctx.files:write(dir .. 'index.lua', idx_body)
              ctx.files:write('/sdcard/XTApps/xtweather/index.lua', idx_body)
              ctx.files:write('/sdcard/XTApps/xtweatherland/index.lua', idx_body)
            end
          end) and true or false
        end
        local function finish()
          busy_label = nil
          status = nil
          update_info = nil
          if auto_ok then
            kit.show({
              title = 'Update ready (v' .. new_ver .. ')',
              lines = {
                'Downloaded and applied to the app folder.',
                'Close and reopen XT Weather to finish.',
                '',
                'If it does not change: All Files -> ' .. fname .. ' -> Install.'
              },
              cancel = function() kit.close() end,
              rows = {
                { { 'Close app now', function() kit.close(); try_quit() end, true } },
                { { 'Later', function() kit.close() end, true } }
              }
            })
          else
            kit.show({
              title = 'Update downloaded',
              lines = { fname .. ' saved to App Files.', 'Open All Files -> ' .. fname .. ' -> Install.', 'Then reopen XT Weather.' },
              cancel = function() kit.close() end,
              rows = { { { 'OK', function() kit.close() end, true } } }
            })
          end
          kit.refresh()
        end
        -- Also refresh the lock screen entry so lock-screen changes apply without a manual install.
        get('https://raw.githubusercontent.com/Valblasp/XT-Weather/main/apps/weather/lockscreen.lua', 'Applying update...', function(d3, err3, lock_body)
          if lock_body and #lock_body > 500 then
            pcall(function()
              if ctx.files and ctx.files.write then
                ctx.files:write(dir .. 'lockscreen.lua', lock_body)
                ctx.files:write('/sdcard/XTApps/xtweather/lockscreen.lua', lock_body)
                ctx.files:write('/sdcard/XTApps/xtweatherland/lockscreen.lua', lock_body)
              end
            end)
          end
          finish()
        end)
      end)
    else
      status = 'Could not save file.'
    end
  end)
end

local function find_place(q)
  get('https://geocoding-api.open-meteo.com/v1/search?count=8&language=en&format=json&name=' ..
      q:gsub('[^A-Za-z0-9%-%._~]', function(c) return string.format('%%%02X', c:byte()) end),
      'Looking for ' .. kit.short(q, 20) .. '...', function(d, err)
    if not d then status = 'Search failed: ' .. friendly_net_error(err); return end
    places = {}
    for _k, p in ipairs(d.results or {}) do
      local where = {}
      if p.admin1 then where[#where + 1] = tostring(p.admin1) end
      if p.country then where[#where + 1] = tostring(p.country) end
      places[#places + 1] = { name = tostring(p.name), lat = tonumber(p.latitude), lon = tonumber(p.longitude),
                              where = table.concat(where, ', ') }
    end
    screen, status = 'places', (#places == 0 and 'No place by that name.' or nil)
  end)
end

local function ask_place()
  local function on_input(c, s)
    local value = s
    if type(value) ~= 'string' and type(c) == 'string' then value = c end
    if type(value) == 'string' and value:match('%S') then find_place(value) end
    kit.refresh()
  end
  local opts = { title = 'Place (city or town)', text = '', max_bytes = 128 }
  local ok = false
  -- The classic text dialog is available on this firmware; use it.
  if ctx.input and ctx.input.text then
    ok = pcall(function() ctx.input:text(opts, on_input) end)
  elseif ctx.input and ctx.input.edit then
    ok = pcall(function() ctx.input:edit(opts, on_input) end)
  end
  if not ok then status = 'Could not open keyboard' end
end

local function open_recent()
  if not cfg.recent or #cfg.recent == 0 then
    toast('No recent cities yet')
    status = 'No recent cities yet'
    return
  end
  screen = 'recent'
end

local function is_lock()
  local L = ctx.lockscreen
  if L and L.is_default then
    local ok, def = pcall(function() return L:is_default() end)
    if ok and type(def) == 'boolean' then return def end
  end
  return cfg.lock == true
end

local function set_lock_enabled(on)
  local L = ctx.lockscreen
  if not L and not (ctx.system and ctx.system.set_as_lockscreen_app) then
    kit.show({
      title = 'Lock Screen Not Available',
      lines = { 'This device firmware did not expose', 'the XTOS Licorice lockscreen interface.' },
      cancel = function() kit.close() end,
      rows = { { { 'OK', function() kit.close() end, true } } }
    })
    return
  end
  if on then
    if L and L.set_default then pcall(function() L:set_default() end)
    elseif ctx.system and ctx.system.set_as_lockscreen_app then pcall(function() ctx.system:set_as_lockscreen_app() end) end
    cfg.lock = true
    save_cfg()
    status = 'Lock screen: active!'
    toast('Lock screen enabled')
  else
    if L and L.clear_default then pcall(function() L:clear_default() end) end
    cfg.lock = false
    save_cfg()
    status = 'Lock screen: off.'
    toast('Lock screen disabled')
  end
end

local function every_text(m)
  m = tonumber(m) or 60
  if m <= 0 then return 'Never' end
  if m < 60 then return m .. ' min' end
  if m == 60 then return '1 hour' end
  return (m // 60) .. ' hours'
end

local function lock_menu()
  local rows = {
    { { 'Every 15 min', function() kit.close(); cfg.every = 15; set_lock_enabled(true); status = 'Lock refresh: 15 min' end, true },
      { 'Every 30 min', function() kit.close(); cfg.every = 30; set_lock_enabled(true); status = 'Lock refresh: 30 min' end, true } },
    { { 'Every hour', function() kit.close(); cfg.every = 60; set_lock_enabled(true); status = 'Lock refresh: 1 hour' end, true },
      { 'Every 3 hours', function() kit.close(); cfg.every = 180; set_lock_enabled(true); status = 'Lock refresh: 3 hours' end, true } },
    { { 'Every 6 hours', function() kit.close(); cfg.every = 360; set_lock_enabled(true); status = 'Lock refresh: 6 hours' end, true },
      { 'Never (manual)', function() kit.close(); cfg.every = 0; set_lock_enabled(true); status = 'Lock refresh: never' end, true } }
  }
  rows[#rows + 1] = { { 'Simplified lock display', function() kit.close(); cfg.sim = not (cfg.sim == true); save_cfg(); status = 'Lock display: ' .. (cfg.sim and 'simplified' or 'full') end, true } }
  if is_lock() then
    rows[#rows + 1] = { { 'Disable lock screen', function() kit.close(); set_lock_enabled(false) end, true } }
  end
  rows[#rows + 1] = { { 'Close', function() kit.close() end, true } }
  kit.show({
    title = 'Lock Screen',
    lines = {
      'Show the forecast on the lock screen.',
      'Refresh interval: ' .. every_text(cfg.every),
      'Display: ' .. (cfg.sim == true and 'Simplified (essentials only)' or 'Full'),
      'Device Off wallpaper must be Default.'
    },
    cancel = function() kit.close() end,
    rows = rows
  })
end

local function toggle_lock() lock_menu() end

local function show_qr()
  if not cfg.lat or not cfg.lon then
    toast('Choose a city first'); status = 'Choose a city first'; return
  end
  local url = 'https://open-meteo.com/en/docs?latitude=' .. tostring(cfg.lat) .. '&longitude=' .. tostring(cfg.lon)
  local label = (cfg.name or 'Location') .. '  (' .. tostring(cfg.lat) .. ', ' .. tostring(cfg.lon) .. ')'
  local ok, img = pcall(function() return ctx.qr:encode(url) end)
  if not ok or not img then
    status = 'QR unavailable on this firmware'; toast('QR unavailable'); return
  end
  qr_img, qr_label, screen = img, label, 'qr'
end

local function open_menu()
  local unit_label = cfg.unit == 'C' and 'Switch to ?F' or 'Switch to ?C'
  local lock_on = is_lock()
  local lock_label = lock_on and ('Lock: ON (' .. every_text(cfg.every) .. ')') or 'Set as Lock Screen'
  local rows = {
    {
      { 'Refresh forecast', function() kit.close(); refresh_forecast() end, true },
      { 'City', function() kit.close(); ask_place() end, true }
    },
    {
      { 'Recent', function() kit.close(); open_recent() end, true },
      { 'QR Location', function() kit.close(); show_qr() end, true }
    },
    {
      { unit_label, function()
          kit.close()
          cfg.unit = cfg.unit == 'C' and 'F' or 'C'
          save_cfg()
          if cfg.lat then refresh_forecast() else kit.refresh() end
        end, true },
      { lock_label, function() kit.close(); lock_menu() end, true }
    },
    {
      { 'Check updates', function() kit.close(); check_update(true) end, true },
      { 'Close', function() kit.close() end, true }
    }
  }
  if update_info then
    table.insert(rows, 3, { { 'Download v' .. update_info.version, function() kit.close(); download_update() end, true } })
  end
  kit.show({
    title = 'XT Weather Menu',
    lines = {
      'City: ' .. (cfg.name or 'not set'),
      'Battery: ' .. ((battery_pct() and (battery_pct() .. '%')) or 'n/a') .. '   Time: ' .. (clock_hhmm() ~= '' and clock_hhmm() or '--:--'),
      'Lock: ' .. (lock_on and ('ON, ' .. every_text(cfg.every)) or 'OFF') .. '   v' .. APP_VERSION
    },
    cancel = function() kit.close() end,
    rows = rows
  })
end

------------------------------------------------------------------ drawing

local function deg(v) return v and (tostring(v) .. '°') or '-' end

local function draw_glass_bar(gg)
  gg:rect(12, L.bar_y, L.w - 24, L.bar_h, { line_width = 2 })
  gg:rect(14, L.bar_y + 2, L.w - 28, L.bar_h - 4, { line_width = 1 })
end

local function draw_button(gg, x, y, w, h, label)
  gg:rect(x, y, w, h, { line_width = 2 })
  local f = kit.font('medium')
  local s = tostring(label)
  while #s > 1 and kit.width(f, s) > w - 10 do s = kit.drop_last(s) end
  gg:text(x + math.floor((w - kit.width(f, s)) / 2), y + math.floor((h - kit.line_h('medium')) / 2), s, { font = f })
end

local function draw_main_portrait(gg)
  local W = L.w
  -- Header (0..44)
  local place_str = kit.short(fc.place, 18)
  local meta = {}
  local clk = clock_hhmm(); if clk ~= '' then meta[#meta + 1] = clk end
  local bp = battery_pct(); if bp then meta[#meta + 1] = bp .. '%' end
  meta[#meta + 1] = 'upd ' .. hhmm(fc.updated) .. (now_sec() - (fc.updated or 0) > STALE_S and ' old' or '')
  local upd_str = table.concat(meta, ' ')
  gg:text(16, 8, place_str, { font = kit.font('large') })
  gg:text(17, 8, place_str, { font = kit.font('large') })
  gg:text(W - kit.width(kit.font('small'), upd_str) - 16, 16, upd_str, { font = kit.font('small') })
  gg:line(0, 44, W, 44, { line_width = 1 })

  local kind, label = X.kind(fc.now_code)
  gg:text(math.floor((W - kit.width(kit.font('large'), label)) / 2), 50, label, { font = kit.font('large') })

  -- Big temperature + icon (44..200)
  local temp = fc.now_t and tostring(fc.now_t) or '-'
  local bx = X.big_number(gg, temp, 20, 80, 88)
  gg:text(bx + 4, 82, '°' .. fc.unit, { font = kit.font('large') })
  X.icon(gg, kind, W - 116, 66, 96)

  local metrics_str = 'Feels ' .. deg(fc.now_feel) .. '   Hum ' .. (fc.now_hum or '-') .. '%   Wind ' .. (fc.now_wind or '-') .. ' km/h'
  gg:text(16, 174, metrics_str, { font = kit.font('small') })
  gg:line(0, 200, W, 200, { line_width = 1 })

  -- Hourly strip (200..336)
  gg:text(math.floor((W - kit.width(kit.font('medium'), 'Hourly')) / 2), 208, 'Hourly', { font = kit.font('medium') })
  local col = W // 6
  for k = 1, 6 do
    local h = fc.hours[(k - 1) * 2 + 1]
    if h then
      local cx = (k - 1) * col
      gg:text(cx + 8, 232, h.time, { font = kit.font('small') })
      X.icon(gg, X.kind(h.code), cx + 12, 252, 30)
      gg:text(cx + 10, 284, deg(h.temp), { font = kit.font('medium') })
      gg:text(cx + 10, 310, (h.rain or 0) .. '%', { font = kit.font('small') })
    end
  end
  gg:line(0, 334, W, 334, { line_width = 1 })

  -- 5-Day Outlook (334..532): 31px pitch leaves 7px clear below each 24px line
  gg:text(math.floor((W - kit.width(kit.font('medium'), '5-Day Outlook')) / 2), 342, '5-Day Outlook', { font = kit.font('medium') })
  for k, d in ipairs(fc.days) do
    if k > 5 then break end
    local y = 370 + (k - 1) * 31
    gg:text(16, y + 4, k == 1 and 'Today' or X.weekday(d.date), { font = kit.font('medium') })
    X.icon(gg, X.kind(d.code), 100, y + 1, 28)
    gg:text(146, y + 4, deg(d.lo) .. ' / ' .. deg(d.hi), { font = kit.font('medium') })
    local rs = 'rain ' .. (d.rain or 0) .. '%'
    gg:text(W - 16 - kit.width(kit.font('small'), rs), y + 6, rs, { font = kit.font('small') })
    if k < 5 then gg:line(16, y + 31, W - 16, y + 31, { line_width = 1 }) end
  end

  -- Details card: the columns spread into the space beside the centered button.
  local d1 = fc.days[1] or {}
  local uv = fc.now_uv
  local sr = (d1.sunrise or ''):match('T(%d%d:%d%d)') or (d1.sunrise or '')
  local ss = (d1.sunset or ''):match('T(%d%d:%d%d)') or (d1.sunset or '')
  local dy = 526
  gg:line(0, dy, W, dy, { line_width = 1 })
  gg:text(math.floor((W - kit.width(kit.font('small'), 'Details')) / 2), dy + 4, 'Details', { font = kit.font('small') })
  local ly = dy + 30
  -- label/value pairs: 22px apart, rows 56px apart, 24px inset from each edge.
  local lx = 24
  gg:text(lx, ly, 'UV', { font = kit.font('small') })
  gg:text(lx, ly + 22, uv and tostring(uv) or '-', { font = kit.font('medium') })
  gg:text(lx, ly + 56, 'Humidity', { font = kit.font('small') })
  gg:text(lx, ly + 78, (fc.now_hum or '-') .. '%', { font = kit.font('medium') })
  gg:text(lx, ly + 112, 'Sunrise', { font = kit.font('small') })
  gg:text(lx, ly + 134, sr ~= '' and sr or '-', { font = kit.font('medium') })
  -- drawn crescent moon (device font has no moon codepoint)
  local moon_name = X.moon_phase(d1.date or '')
  X.moon(gg, math.floor(W / 2), ly + 50, 26)
  gg:text(math.floor((W - kit.width(kit.font('small'), moon_name)) / 2), ly + 82, moon_name, { font = kit.font('small') })
  local rx = W - 24
  local function rlabel(txt, y) gg:text(rx - kit.width(kit.font('small'), txt), y, txt, { font = kit.font('small') }) end
  local function rvalue(txt, y) gg:text(rx - kit.width(kit.font('medium'), txt), y, txt, { font = kit.font('medium') }) end
  rlabel('Wind', ly)
  rvalue((fc.now_wind or '-') .. ' km/h', ly + 22)
  rlabel('Pressure', ly + 56)
  rvalue(fc.now_pressure and (tostring(fc.now_pressure) .. ' hPa') or 'n/a', ly + 78)
  rlabel('Sunset', ly + 112)
  rvalue(ss ~= '' and ss or '-', ly + 134)
end

local function draw_main_landscape(gg)
  local W = L.w
  -- Clean header
  local place_str = kit.short(fc.place, 26)
  local meta = {}
  local clk = clock_hhmm(); if clk ~= '' then meta[#meta + 1] = clk end
  local bp = battery_pct(); if bp then meta[#meta + 1] = bp .. '%' end
  meta[#meta + 1] = 'upd ' .. hhmm(fc.updated) .. (now_sec() - (fc.updated or 0) > STALE_S and ' old' or '')
  local upd_str = table.concat(meta, ' ')
  gg:text(16, 10, place_str, { font = kit.font('large') })
  gg:text(17, 10, place_str, { font = kit.font('large') })
  gg:text(W - kit.width(kit.font('small'), upd_str) - 16, 18, upd_str, { font = kit.font('small') })
  gg:line(0, 44, W, 44, { line_width = 1 })

  local kind, label = X.kind(fc.now_code)
  gg:text(20, 54, label, { font = kit.font('large') })
  local temp = fc.now_t and tostring(fc.now_t) or '-'
  local bx = X.big_number(gg, temp, 20, 78, 72)
  gg:text(bx + 4, 78, '°' .. fc.unit, { font = kit.font('large') })
  X.icon(gg, kind, 260, 56, 84)

  -- single line metrics in left panel
  local metrics_str = 'Feels ' .. deg(fc.now_feel) .. '   Hum ' .. (fc.now_hum or '-') .. '%   Wind ' .. (fc.now_wind or '-') .. ' km/h'
  gg:text(20, 168, metrics_str, { font = kit.font('small') })

  -- Divider between current and daily
  gg:line(375, 44, 375, 206, { line_width = 1 })
  gg:line(0, 206, W, 206, { line_width = 1 })

  for k, d in ipairs(fc.days) do
    if k <= 4 then
      local y = 48 + (k - 1) * 38
      gg:text(390, y + 6, k == 1 and 'Today' or X.weekday(d.date), { font = kit.font('medium') })
      X.icon(gg, X.kind(d.code), 485, y, 32)
      gg:text(535, y + 6, deg(d.lo) .. ' / ' .. deg(d.hi), { font = kit.font('medium') })
      local rs = 'rain ' .. (d.rain or 0) .. '%'
      gg:text(W - 16 - kit.width(kit.font('small'), rs), y + 8, rs, { font = kit.font('small') })
      if k < 4 then gg:line(390, y + 38, W - 16, y + 38, { line_width = 1 }) end
    end
  end

  local slots = 8
  local col = W // slots
  gg:text(16, 214, 'Hourly', { font = kit.font('medium') })
  for k = 1, slots do
    local h = fc.hours[k]
    if h then
      local cx = (k - 1) * col
      gg:text(cx + 18, 236, h.time, { font = kit.font('small') })
      X.icon(gg, X.kind(h.code), cx + 22, 256, 34)
      gg:text(cx + 20, 296, deg(h.temp), { font = kit.font('medium') })
      gg:text(cx + 20, 318, (h.rain or 0) .. '%', { font = kit.font('small') })
    end
  end
  gg:line(0, 342, W, 342, { line_width = 1 })

  -- Details strip (342..390); status line sits at 394, buttons start at 418.
  local d1 = fc.days[1] or {}
  local sr = (d1.sunrise or ''):match('T(%d%d:%d%d)') or (d1.sunrise or '')
  local ss = (d1.sunset or ''):match('T(%d%d:%d%d)') or (d1.sunset or '')
  local line1 = 'UV ' .. (fc.now_uv and tostring(fc.now_uv) or '-') ..
                '     Humidity ' .. (fc.now_hum or '-') .. '%' ..
                '     Sunrise ' .. (sr ~= '' and sr or '-')
  local pressure = fc.now_pressure and (tostring(fc.now_pressure) .. ' hPa') or 'n/a'
  local moon_name = X.moon_phase(d1.date or '')
  local line2 = 'Wind ' .. (fc.now_wind or '-') .. ' km/h' ..
                '     Pressure ' .. pressure ..
                '     Sunset ' .. (ss ~= '' and ss or '-')
  gg:text(16, 348, line1, { font = kit.font('small') })
  gg:text(16, 370, line2, { font = kit.font('small') })
  X.moon(gg, W - 36, 356, 14)
  gg:text(W - 72 - kit.width(kit.font('small'), moon_name), 372, moon_name, { font = kit.font('small') })
end

local function draw_main(gg)
  if not fc then
    gg:text(16, 16, 'XT Weather', { font = kit.font('large') })
    gg:text(16, L.is_land and 80 or 140, cfg.lat and 'Tap Menu > Refresh for the forecast.' or 'Tap Menu > City to choose where.', { font = kit.font('medium') })
    return
  end
  if L.is_land then
    draw_main_landscape(gg)
  else
    draw_main_portrait(gg)
  end
end

local function draw_places(gg)
  local W = L.w
  gg:text(16, 16, 'Choose the place', { font = kit.font('large') })
  if not L.is_land then
    gg:line(0, 84, W, 84)
    for k, p in ipairs(places) do
      local y = 96 + (k - 1) * 76
      gg:text(20, y + 6, kit.short(p.name, 30), { font = kit.font('medium') })
      gg:text(20, y + 38, kit.short(p.where, 46), { font = kit.font('small') })
      gg:line(16, y + 70, W - 16, y + 70)
    end
  else
    gg:line(0, 46, W, 46)
    gg:line(395, 46, 395, L.bar_y - 8)
    for k, p in ipairs(places) do
      if k <= 8 then
        local col_idx = (k <= 4) and 0 or 1
        local row_idx = (k <= 4) and (k - 1) or (k - 5)
        local bx = (col_idx == 0) and 20 or 415
        local lx1 = (col_idx == 0) and 16 or 410
        local lx2 = (col_idx == 0) and 380 or (W - 16)
        local y = 52 + row_idx * 76
        gg:text(bx, y + 6, kit.short(p.name, 26), { font = kit.font('medium') })
        gg:text(bx, y + 38, kit.short(p.where, 38), { font = kit.font('small') })
        gg:line(lx1, y + 70, lx2, y + 70)
      end
    end
  end
end


local function draw_recent(gg)
  local W = L.w
  gg:text(16, 16, 'Recent cities', { font = kit.font('large') })
  gg:text(16, 52, 'Tap a city to load it instantly.', { font = kit.font('small') })
  local items = cfg.recent or {}
  if not L.is_land then
    gg:line(0, 84, W, 84)
    if #items == 0 then
      gg:text(20, 120, 'No recent cities yet.', { font = kit.font('medium') })
      return
    end
    for k, place in ipairs(items) do
      if k > 8 then break end
      local y = 96 + (k - 1) * 76
      gg:text(20, y + 6, kit.short(place.name, 30), { font = kit.font('medium') })
      gg:text(20, y + 38, kit.short(place.where or '', 46), { font = kit.font('small') })
      gg:line(16, y + 70, W - 16, y + 70)
    end
  else
    gg:line(0, 46, W, 46)
    gg:line(395, 46, 395, L.bar_y - 8)
    if #items == 0 then
      gg:text(20, 110, 'No recent cities yet.', { font = kit.font('medium') })
      return
    end
    for k, place in ipairs(items) do
      if k > 8 then break end
      local col = (k <= 4) and 0 or 1
      local row = (k <= 4) and (k - 1) or (k - 5)
      local bx = (col == 0) and 20 or 415
      local y = 52 + row * 76
      gg:text(bx, y + 6, kit.short(place.name, 26), { font = kit.font('medium') })
      gg:text(bx, y + 38, kit.short(place.where or '', 38), { font = kit.font('small') })
      gg:line((col == 0) and 16 or 410, y + 70, (col == 0) and 380 or (W - 16), y + 70)
    end
  end
end

local function draw_qr(gg)
  local W = L.w
  gg:text(16, 16, 'Location QR', { font = kit.font('large') })
  gg:text(16, 52, kit.short(qr_label or (cfg.name or 'Location'), 44), { font = kit.font('small') })
  gg:line(0, 84, W, 84)
  if qr_img then
    local size = L.is_land and 260 or 320
    local x = math.floor((W - size) / 2)
    local y = L.is_land and 96 or 180
    pcall(function() gg:image(qr_img, x, y, { w = size, h = size }) end)
    local hint = 'Scan to open forecast coordinates'
    gg:text(math.floor((W - kit.width(kit.font('small'), hint)) / 2), y + size + 16, hint, { font = kit.font('small') })
  else
    gg:text(20, 140, 'QR not available.', { font = kit.font('medium') })
  end
end

local function buttons()
  if screen == 'places' then return { 'Back', 'Search again' } end
  if screen == 'recent' then return { 'Back', 'Search city' } end
  if screen == 'qr' then return { 'Back', 'Menu' } end
  -- One compact centered button; Refresh and update download live in the menu.
  return { 'Menu' }
end

local function button_rect(k, n)
  if n == 1 and screen ~= 'places' then
    -- Single small centered rectangle; no full-width bar around it.
    local bw, bh = 132, 44
    return math.floor((L.w - bw) / 2), L.bar_y + math.floor((L.bar_h - bh) / 2), bw, bh
  end
  local bw = math.floor((L.w - 24 - (n - 1) * 8) / n)
  return 12 + (k - 1) * (bw + 8), L.bar_y, bw, L.bar_h
end

function on_draw(c, gg)
  if not gg then return end
  local ok, e = pcall(function()
    L = layout(gg)
    gg:clear(0)
    if kit.modal() then kit.draw_modal(gg); return end
    if screen == 'places' then draw_places(gg)
    elseif screen == 'recent' then draw_recent(gg)
    elseif screen == 'qr' then draw_qr(gg)
    else draw_main(gg) end
    local line = busy_label or status or ERR
    if line then
      local s = kit.short(tostring(line), L.is_land and 80 or 26)
      if L.is_land then
        gg:text(12, L.bar_y - 24, s, { font = kit.font('small') })
      else
        -- Centered above the small button: the side columns stay clear.
        gg:text(math.floor((L.w - kit.width(kit.font('small'), s)) / 2), L.bar_y - 22, s, { font = kit.font('small') })
      end
    end
    local bs = buttons()
    for k, b in ipairs(bs) do
      local x, y, bw, bh = button_rect(k, #bs)
      draw_button(gg, x, y, bw, bh, b)
    end
  end)
  if not ok then pcall(function() gg:text(8, L.h - 60, kit.short('draw ERR ' .. tostring(e), 46)) end) end
end

------------------------------------------------------------------ input

local function tap(x, y)
  if kit.tap_modal(x, y) then return end
  local bs = buttons()
  for k, b in ipairs(bs) do
    local bx, by, bw, bh = button_rect(k, #bs)
    if x >= bx and x < bx + bw and y >= by and y < by + bh then
      status = nil
      if b == 'Update' then download_update()
      elseif b == 'Refresh' then refresh_forecast()
      elseif b == 'Menu' then open_menu()
      elseif b == 'Search again' or b == 'Search city' then ask_place()
      elseif b == 'Back' then screen = 'main'
      else
        cfg.unit = cfg.unit == 'C' and 'F' or 'C'
        save_cfg()
        refresh_forecast()
      end
      return
    end
  end
  if screen == 'places' then
    local p = nil
    if not L.is_land and y >= 96 then
      p = places[(y - 96) // 76 + 1]
    elseif L.is_land and y >= 52 and y < L.bar_y - 8 then
      local row = (y - 52) // 76
      if row >= 0 and row < 4 then
        local idx = (x < 395) and (row + 1) or (row + 5)
        p = places[idx]
      end
    end
    if p then choose_place(p) end
    return
  end
  if screen == 'recent' then
    if y >= 96 then
      local items = cfg.recent or {}
      local p = nil
      if not L.is_land then
        p = items[(y - 96) // 76 + 1]
      elseif y < L.bar_y - 8 then
        local row = (y - 96) // 76
        if row >= 0 and row < 4 then p = items[(x < 395) and (row + 1) or (row + 5)] end
      end
      if p then choose_place(p) end
    end
    return
  end
end

try_quit = function()
  pcall(function()
    if ctx.quit then ctx:quit()
    elseif ctx.system and ctx.system.quit then ctx.system:quit()
    elseif ctx.system and ctx.system.exit then ctx.system:exit()
    end
  end)
end

function on_input(c, ev)
  ERR = nil
  local ok, e = pcall(function()
    if type(ev) ~= 'table' then return end
    if ev.type == 'pointer' and ev.phase == 'up' then tap(ev.x or 0, ev.y or 0)
    elseif ev.type == 'key' and kit.key_accepted(ev) then
      if ev.key == 'home' or ev.key == 'menu' then
        try_quit()
        return false
      elseif kit.modal() then
        if ev.key == 'back' and kit.modal().cancel then kit.modal().cancel() end
      elseif ev.key == 'back' and (screen == 'places' or screen == 'recent' or screen == 'qr') then screen = 'main'
      elseif ev.key == 'back' then
        try_quit()
        return false
      end
    end
  end)
  if not ok then ERR = tostring(e) end
  kit.refresh()
  return true
end

local function maybe_tick()
  if kit.modal() or screen ~= 'main' then return end
  local t = now_sec()
  if t == 0 then return end
  if tick_acc ~= 0 and t - tick_acc < 60 then return end
  tick_acc = t
  local meta = (clock_hhmm() or '') .. '|' .. tostring(battery_pct() or '') .. '|' .. tostring(fc and fc.updated or '')
  if meta ~= last_header then
    last_header = meta
    kit.refresh()
  end
end

function on_tick(c) pcall(maybe_tick) end

function on_load(c)
  local ok, e = pcall(load_cfg)
  if not ok then ERR = tostring(e) end
  pcall(function() ctx:set_tick(60000) end)
  if cfg.lat then refresh_forecast() else check_update() end
end

function on_leave() pcall(function() ctx.net:keep_wifi(1) end) end

if rawget(_G, '__TEST') then
  __TEST.api = { X = X, fc = function() return fc end, cfg = cfg, screen = function() return screen end,
                 places = function() return places end, status = function() return status end }
end
