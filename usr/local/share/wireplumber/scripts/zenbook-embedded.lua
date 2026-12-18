-- Zenbook S16 UM5606WA: Music EQ and peak limiter on the speaker port only.
local utils = require ("common-utils")
-- Keep the graph below ALSA's 511-byte string limit. Send controls as floats.
local graph = [=[{ nodes = [ { type = lv2 name = eq plugin = "http://lsp-plug.in/plugins/lv2/para_equalizer_x32_lr" } { type = lv2 name = max plugin = "urn:zamaudio:ZaMaximX2" control = { rel = 25.0 gain = 0.0 thresh = 0.0 } } ] inputs = [ "eq:in_l" "eq:in_r" ] links = [ { output = "eq:out_l" input = "max:lv2_audio_in_1" } { output = "eq:out_r" input = "max:lv2_audio_in_2" } ] outputs = [ "max:lv2_audio_out_1" "max:lv2_audio_out_2" ] }]=]
-- Brighter: frequency (Hz), linear gain, Q, APO direct mode.
local bands = {
  { 25, 0.9780683761156046, 1.05, 6 },
  { 40, 1.0560517206971463, 1.05, 6 },
  { 65, 1.1669456493370949, 1.05, 6 },
  { 100, 1.349788078973197, 1.05, 6 },
  { 160, 1.3546559018929734, 1.05, 6 },
  { 255, 1.1584247111271186, 1.05, 6 },
  { 410, 1.0511207594468368, 1.05, 6 },
  { 650, 0.8132316594688594, 1.05, 6 },
  { 1000, 0.6292536260587859, 1.05, 6 },
  { 1600, 0.7643459204274682, 1.05, 6 },
  { 2600, 0.9688740623882077, 1.05, 6 },
  { 4100, 1.0301597338600803, 1.05, 6 },
  { 6500, 1.1962971823835964, 1.05, 6 },
  { 10300, 1.1940686683015806, 1.05, 6 },
  { 16500, 1.0511948813986576, 1.05, 6 },
  { 1200, 1.0715193052376064, 1.05, 6 },
  { 3150, 1.0839269140212036, 1.1, 6 },
  { 8500, 1.2589254117941673, 0.9, 6 },
}
local function settings (speakers)
  local params = { "audioconvert.filter-graph.16", speakers and graph or Pod.None () }
  if not speakers then return params end
  params = {}
  local function control (name, value)
    table.insert (params, "eq:" .. name)
    table.insert (params, Pod.Float (value))
  end
  control ("mode", 0)
  for _, ch in ipairs ({ "l", "r" }) do
    control ("ife_" .. ch, 0)
    control ("ofe_" .. ch, 0)
    for i, band in ipairs (bands) do
      local key = ch .. "_" .. (i - 1)
      control ("ft" .. key, 1)
      control ("fm" .. key, band[4])
      control ("s" .. key, 0)
      control ("f" .. key, band[1])
      control ("q" .. key, band[3])
      control ("g" .. key, band[2])
    end
    for i = #bands, 31 do control ("ft" .. ch .. "_" .. i, 0) end
  end
  return params
end
local previous, active
SimpleEventHook {
  name = "zenbook/embedded-speakers",
  interests = {
    EventInterest {
      Constraint { "event.type", "c", "device-added", "device-removed",
        "node-added", "node-removed", "session-item-added" }
    },
    EventInterest {
      Constraint { "event.type", "=", "device-params-changed" },
      Constraint { "event.subject.param-id", "=", "Route" }
    }
  },
  execute = function ()
    local sink = utils.get_object_manager ("node"):lookup {
      Constraint { "node.name", "=", "alsa_output.pci-0000_c4_00.6.analog-stereo" }
    }
    if not sink then previous = nil; return end
    local card = utils.get_object_manager ("device"):lookup {
      Constraint { "device.name", "=", "alsa_card.pci-0000_c4_00.6" }
    }
    local speakers = false
    if card then
      for p in card:iterate_params ("Route") do
        local route = utils.parseParam (p, "Route")
        if route and route.name == "analog-output-speaker" then speakers = true end
      end
    end
    if previous == sink and active == speakers then return end
    if speakers then
      sink:set_params ("Props", Pod.Object {
        "Spa:Pod:Object:Param:Props", "Props",
        params = Pod.Struct { "audioconvert.filter-graph.16", graph }
      })
    end
    sink:set_params ("Props", Pod.Object {
      "Spa:Pod:Object:Param:Props", "Props",
      params = Pod.Struct (settings (speakers))
    })
    previous, active = sink, speakers
  end
}:register ()
