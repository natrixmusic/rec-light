-- Voor hulp/proef_reaper.py: laat een echte Reaper drie seconden opnemen, stoppen en gewoon afspelen. Alles komt in het verslag.
local r, soort, uit = reaper, os.getenv('REC_SOORT'), io.open(os.getenv('REC_VERSLAG'), 'w')
if not soort or not uit then return end
local function z(...) uit:write(table.concat({...}, '\t'), '\n'); uit:flush() end
z('reaper', r.GetAppVersion())
for i = 0, r.GetNumMIDIInputs() - 1 do local ok, n = r.GetMIDIInputName(i, ''); if ok then z('midi-in', i, n) end end
for i = 0, r.GetNumMIDIOutputs() - 1 do local ok, n = r.GetMIDIOutputName(i, ''); if ok then z('midi-uit', i, n) end end
for _, k in ipairs({'MODE', 'IDENT_IN', 'IDENT_OUT', 'BSIZE', 'SRATE'}) do local ok, v = r.GetAudioDeviceInfo(k, ''); z('geluid', k, ok and v or '-') end
r.InsertTrackAtIndex(0, true)
local spoor, fase, begin = r.GetTrack(0, 0), 1, r.time_precise()
r.SetMediaTrackInfo_Value(spoor, 'I_RECMODE', 1) -- neemt de uitgang van het spoor op, dus zonder microfoon
r.SetMediaTrackInfo_Value(spoor, 'I_RECARM', 1)
if soort == 'VST3' or soort == 'AU' then z('plugin', r.TrackFX_AddByName(r.GetMasterTrack(0), soort .. ':Rec-licht', false, -1)) end
z('klaargezet')
if soort == 'kijk' then z('klaar') return end
local stappen = {
  {4.0, function() z('opname'); r.Main_OnCommand(1013, 0) end},    -- Transport: Record
  {7.0, function() z('stand', r.GetPlayState()) end},
  {7.1, function() z('stop'); r.Main_OnCommand(40667, 0) end},     -- Transport: Stop (save all recorded media)
  {9.5, function() z('speel'); r.Main_OnCommand(1007, 0) end},     -- Transport: Play
  {11.5, function() z('stand', r.GetPlayState()); r.Main_OnCommand(1016, 0) end},
  {12.5, function() z('klaar') end},
}
local function loop()
  if r.time_precise() - begin >= stappen[fase][1] then stappen[fase][2](); fase = fase + 1 end
  if stappen[fase] then r.defer(loop) end
end
loop()
