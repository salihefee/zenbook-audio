-- Zenbook S16 UM5606WA: Music EQ and peak limiter on the speaker port only.
local utils = require ("common-utils")
-- Keep the graph below ALSA's 511-byte string limit. Send controls as floats.
local graph = [=[{ nodes = [ { type = lv2 name = eq plugin = "http://lsp-plug.in/plugins/lv2/para_equalizer_x32_lr" } { type = lv2 name = max plugin = "urn:zamaudio:ZaMaximX2" control = { rel = 25.0 gain = 0.0 thresh = 0.0 } } ] inputs = [ "eq:in_l" "eq:in_r" ] links = [ { output = "eq:out_l" input = "max:lv2_audio_in_1" } { output = "eq:out_r" input = "max:lv2_audio_in_2" } ] outputs = [ "max:lv2_audio_out_1" "max:lv2_audio_out_2" ] }]=]
-- Frequency in Hz and linear gain, identical on both channels.
local bands = {
  { 25, 1.0 },
  { 40, 1.188502227 },
  { 65, 1.412537545 },
  { 100, 1.584893192 },
  { 160, 1.678804018 },
  { 255, 1.412537545 },
  { 410, 1.059253725 },
  { 650, 0.707945784 },
  { 1000, 0.562341325 },
  { 1600, 0.595662144 },
  { 2600, 0.841395142 },
  { 4100, 1.059253725 },
  { 6500, 1.188502227 },
  { 10300, 1.258925412 },
  { 16500, 1.059253725 },
  -- Earshot A: frequency, linear gain, Q, filter mode (6 = APO direct).
  { 115, 1.188502227, 0.95, 6 },
  { 1050, 0.707945784, 1.0, 6 },
  { 8500, 1.188502227, 0.9, 6 },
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
      control ("fm" .. key, band[4] or 0)
      control ("s" .. key, 0)
      control ("f" .. key, band[1])
      control ("q" .. key, band[3] or 4.36)
      control ("g" .. key, band[2])
    end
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
