# Test de blueprint in een echte Home Assistant met proeflampen, ook samen met het echte script voor Live. Zie proef.sh.
import asyncio, json, os, pathlib, shutil, signal, subprocess, sys, time, types
import aiohttp, yaml
HIER = pathlib.Path(__file__).resolve().parent; WERK = pathlib.Path(sys.argv[1]); CFG = WERK / 'cfg'; U = 'http://127.0.0.1:8123'
ok = []
def t(n, v, x=''):
    ok.append(bool(v)); print('goed ' if v else 'FOUT ', n, '' if v else x, flush=True)

# 1. De Engelse en de Nederlandse blueprint doen precies hetzelfde, enkel de woorden verschillen
class Lader(yaml.SafeLoader): pass
Lader.add_constructor('!input', lambda l, n: 'INPUT ' + n.value)
def kern(f):
    d = yaml.load((HIER / f).read_text(), Lader)
    def kaal(i): return {k: ({**{a: b for a, b in v.items() if a not in ('name', 'description', 'input')}, **({'input': kaal(v['input'])} if 'input' in v else {})}) for k, v in i.items()}
    b = d.pop('blueprint'); return d, kaal(b['input']), b['homeassistant'], b['domain']
t('Engels en Nederlands doen hetzelfde', kern('rec-licht.yaml') == kern('rec-licht-nl.yaml'))

# 2. Een verse Home Assistant
(CFG / 'blueprints/automation/rec').mkdir(parents=True)
for f in ('rec-licht.yaml', 'rec-licht-nl.yaml'): shutil.copy(HIER / f, CFG / 'blueprints/automation/rec' / f)
(CFG / 'automations.yaml').write_text('[]')
(CFG / 'configuration.yaml').write_text('''homeassistant: {name: Proef, latitude: 51, longitude: 4, elevation: 5, unit_system: metric, time_zone: Europe/Brussels}
http:
api:
websocket_api:
webhook:
config:
automation: !include automations.yaml
scene:
script:
trace:
switch: [{platform: proeflampen}]
light:
  - platform: proeflampen
  - {platform: group, name: Groepje, entities: [light.bed_light, light.kitchen_lights]}
''')
# proeflampen van elke soort: kleur, kleur met apart wit, enkel aan en uit, en een stekker
P = CFG / 'custom_components/proeflampen'; P.mkdir(parents=True); (P / '__init__.py').write_text('')
(P / 'manifest.json').write_text(json.dumps({'domain': 'proeflampen', 'name': 'Proeflampen', 'version': '1.0.0', 'codeowners': [], 'documentation': 'https://example.com', 'iot_class': 'calculated', 'requirements': [], 'dependencies': []}))
(P / 'light.py').write_text('''from homeassistant.components.light import LightEntity
LAMPEN = {'Bed Light': ['hs', 'color_temp'], 'Ceiling Lights': ['hs', 'color_temp'], 'Kitchen Lights': ['hs', 'color_temp'], 'Office RGBW Lights': ['rgbw'], 'Living Room RGBWW Lights': ['rgbww'], 'Entrance Color White Lights': ['hs', 'white'], 'Gewone lamp': ['onoff']}
class Lamp(LightEntity):
    _attr_should_poll = False; _attr_is_on = False; _attr_brightness = 180; _attr_min_color_temp_kelvin = 2000; _attr_max_color_temp_kelvin = 6500
    def __init__(self, naam, soorten): self._attr_name = naam; self._attr_unique_id = naam; self._attr_supported_color_modes = set(soorten); self._attr_color_mode = soorten[0]; self._attr_hs_color = (30, 60)
    async def async_turn_on(self, **k):
        self._attr_is_on = True
        for sleutel, soort in (('hs_color', 'hs'), ('rgbw_color', 'rgbw'), ('rgbww_color', 'rgbww'), ('color_temp_kelvin', 'color_temp')):
            if k.get(sleutel) is not None: self._attr_color_mode = soort; setattr(self, '_attr_' + sleutel, k[sleutel])
        if k.get('brightness') is not None: self._attr_brightness = k['brightness']
        if k.get('white') is not None: self._attr_color_mode = 'white'; self._attr_brightness = k['white']
        self.async_write_ha_state()
    async def async_turn_off(self, **k): self._attr_is_on = False; self.async_write_ha_state()
async def async_setup_platform(hass, config, add, info=None): add([Lamp(n, s) for n, s in LAMPEN.items()])
''')
(P / 'switch.py').write_text('''from homeassistant.components.switch import SwitchEntity
class Stekker(SwitchEntity):
    _attr_should_poll = False; _attr_is_on = False; _attr_name = 'Decorative Lights'; _attr_unique_id = 'stekker'
    async def async_turn_on(self, **k): self._attr_is_on = True; self.async_write_ha_state()
    async def async_turn_off(self, **k): self._attr_is_on = False; self.async_write_ha_state()
async def async_setup_platform(hass, config, add, info=None): add([Stekker()])
''')
HASS = str(pathlib.Path(sys.executable).parent / 'hass')
subprocess.run([HASS, '--script', 'auth', '-c', str(CFG), 'add', 'proef', 'proefproef'], check=True, stdout=subprocess.DEVNULL)

async def token(s):
    c = U + '/'
    f = await (await s.post(U + '/auth/login_flow', json={'client_id': c, 'handler': ['homeassistant', None], 'redirect_uri': c})).json()
    r = await (await s.post(f"{U}/auth/login_flow/{f['flow_id']}", json={'client_id': c, 'username': 'proef', 'password': 'proefproef'})).json()
    return (await (await s.post(U + '/auth/token', data={'grant_type': 'authorization_code', 'code': r['result'], 'client_id': c})).json())['access_token']

async def main():
    async with aiohttp.ClientSession() as s:
        for _ in range(240):
            try:
                if (await s.get(U + '/manifest.json')).status in (200, 404): break
            except aiohttp.ClientError: pass
            await asyncio.sleep(.5)
        h = {'Authorization': 'Bearer ' + await token(s)}
        for _ in range(240):
            r = await s.get(U + '/api/config', headers=h)
            if r.status == 200 and (await r.json()).get('state') == 'RUNNING': break
            await asyncio.sleep(1)
        async def st(e): r = await s.get(f'{U}/api/states/{e}', headers=h); return await r.json() if r.status == 200 else None
        async def dienst(d, **k): r = await s.post(f'{U}/api/services/{d}', headers=h, json=k); assert r.status == 200, (d, await r.text())
        async def haak(o, id='rec-licht', **k): r = await s.post(f'{U}/api/webhook/{id}', json={'recording': o, 'source': 'arrangement', 'from': 'app', **k}); await asyncio.sleep(.6); return r.status
        ws = await s.ws_connect(U + '/api/websocket'); await ws.receive_json(); await ws.send_json({'type': 'auth', 'access_token': h['Authorization'][7:]}); await ws.receive_json(); nr = [0]
        async def w(**k):
            nr[0] += 1; await ws.send_json({'id': nr[0], **k})
            while True:
                m = await ws.receive_json()
                if m.get('id') == nr[0] and m['type'] == 'result': return m
        for _ in range(200):
            if await st('light.bed_light') and await st('light.groepje') and await st('switch.decorative_lights'): break
            await asyncio.sleep(.5)
        lijst = await w(type='blueprint/list', domain='automation')
        eigen = [v for k, v in lijst['result'].items() if k.startswith('rec/')]
        t('Home Assistant aanvaardt beide blueprints', len(eigen) == 2 and all('metadata' in x for x in eigen), lijst)
        async def maak(id, bp='rec-licht.yaml', **invoer):
            r = await s.post(f'{U}/api/config/automation/config/{id}', headers=h, json={'alias': id, 'use_blueprint': {'path': 'rec/' + bp, 'input': invoer}})
            tekst = await r.text(); await asyncio.sleep(1.2); return r.status, tekst
        L = ['light.bed_light', 'light.ceiling_lights', 'light.kitchen_lights', 'light.office_rgbw_lights', 'light.living_room_rgbww_lights', 'light.entrance_color_white_lights', 'light.gewone_lamp', 'switch.decorative_lights']
        r = await maak('rec_proef', lights=L, silence=20)
        t('automatisering gemaakt', r[0] == 200, r)
        a = await st('automation.rec_proef'); t('en ze staat aan', a and a['state'] == 'on', a)
        def rood(x): c = x['attributes'].get('rgb_color'); return x['state'] == 'on' and (c is None or (c[0] > 220 and c[1] < 40 and c[2] < 40))
        async def alles(l=L): return {e: await st(e) for e in l}
        async def beeld(l=L): return {e: (v['state'], v['attributes'].get('color_mode'), tuple(v['attributes'].get('rgb_color') or ()), v['attributes'].get('brightness'), v['attributes'].get('color_temp_kelvin')) for e, v in (await alles(l)).items()}
        # beginstand: van alles door elkaar
        await dienst('light/turn_off', entity_id='light.bed_light')
        await dienst('light/turn_on', entity_id='light.ceiling_lights', color_temp_kelvin=4000, brightness=80)
        await dienst('light/turn_on', entity_id='light.kitchen_lights', rgb_color=[0, 80, 255], brightness=120)
        await dienst('light/turn_on', entity_id='light.office_rgbw_lights', rgbw_color=[0, 0, 0, 255], brightness=60)
        await dienst('light/turn_off', entity_id='light.living_room_rgbww_lights')
        await dienst('light/turn_on', entity_id='light.entrance_color_white_lights', white=200)
        await dienst('switch/turn_off', entity_id='switch.decorative_lights'); await dienst('light/turn_off', entity_id='light.gewone_lamp')
        voor = await beeld()
        await haak(False); t('"stop" zonder opname verandert niets', await beeld() == voor, await beeld())
        t('antwoord 200', await haak(True) == 200)
        nu = await alles(); t('alle lampen rood, stekker aan', all(rood(v) for v in nu.values()), await beeld())
        t('op volle sterkte', all(v['attributes'].get('brightness', 255) == 255 for v in nu.values()), await beeld())
        n = (await st('light.bed_light'))['last_updated']; await haak(True); await haak(True)
        t('herhalen stuurt niets dubbel', (await st('light.bed_light'))['last_updated'] == n)
        await dienst('light/turn_on', entity_id='light.kitchen_lights', rgb_color=[0, 255, 0]); await dienst('light/turn_off', entity_id='light.bed_light')
        await haak(True); nu = await alles(); t('een lamp die iemand omzet, wordt weer rood', all(rood(v) for v in nu.values()), await beeld())
        await haak(False); await asyncio.sleep(.5); na = await beeld(); t('na de opname: alles terug zoals het was', na == voor, {k: (voor[k], na[k]) for k in voor if voor[k] != na[k]})
        t('tijdelijke scène opgeruimd', await st('scene.rec_licht_rec_proef') is None, await st('scene.rec_licht_rec_proef'))
        # heel korte opname, alles vlak na elkaar
        await asyncio.gather(*[s.post(f'{U}/api/webhook/rec-licht', json={'recording': x}) for x in (True,)]); await s.post(f'{U}/api/webhook/rec-licht', json={'recording': False}); await asyncio.sleep(1.2)
        na = await beeld(); t('heel korte opname: ook dan alles terug', na == voor, {k: (voor[k], na[k]) for k in voor if voor[k] != na[k]})
        await asyncio.gather(*[s.post(f'{U}/api/webhook/rec-licht', json={'recording': True}) for _ in range(4)]); await asyncio.sleep(1)
        nu = await alles(); t('vier seintjes tegelijk: rood', all(rood(v) for v in nu.values()), await beeld())
        await haak(False); await asyncio.sleep(.6); na = await beeld(); t('en weer terug', na == voor, {k: (voor[k], na[k]) for k in voor if voor[k] != na[k]})
        # brandt een lamp al zwak rood, dan gaat ze toch voluit, en daarna terug naar zwak rood
        await dienst('light/turn_on', entity_id='light.bed_light', rgb_color=[255, 0, 0], brightness=20); v1 = await beeld(); await haak(True); t('zwak rood wordt voluit rood', (await st('light.bed_light'))['attributes']['brightness'] == 255); await haak(False); await asyncio.sleep(.5); t('en daarna weer zwak rood', await beeld() == v1, await beeld()); await dienst('light/turn_off', entity_id='light.bed_light')
        # stilte
        await haak(True); t0 = time.time(); await asyncio.sleep(12); await haak(True); await asyncio.sleep(12); t('zolang er seintjes komen blijft het rood', rood(await st('light.kitchen_lights')))
        await asyncio.sleep(10); na = await beeld(); t('na 20 seconden stilte vanzelf terug', na == voor, {k: (voor[k], na[k]) for k in voor if voor[k] != na[k]})
        # knop "Uitvoeren"
        knop = asyncio.create_task(dienst('automation/trigger', entity_id='automation.rec_proef')); await asyncio.sleep(1.2); t('knop Uitvoeren: rood', all(rood(v) for v in (await alles()).values()), await beeld())
        await knop; await asyncio.sleep(.5); na = await beeld(); t('knop Uitvoeren: daarna vanzelf terug', na == voor, {k: (voor[k], na[k]) for k in voor if voor[k] != na[k]})
        # lamp zonder stroom
        echt = await st('light.bed_light')
        async def zet(e, state, attr): await s.post(f'{U}/api/states/{e}', headers=h, json={'state': state, 'attributes': attr})
        await zet('light.bed_light', 'unavailable', {'supported_color_modes': ['hs', 'color_temp'], 'supported_features': 4})
        await haak(True); t('lamp zonder stroom: de rest wordt rood', all(rood(v) for e, v in (await alles()).items() if e != 'light.bed_light'), await beeld())
        await zet('light.bed_light', 'on', {**echt['attributes'], 'rgb_color': [255, 240, 200], 'color_mode': 'hs', 'brightness': 255}); await asyncio.sleep(1)
        t('krijgt ze stroom tijdens de opname: meteen rood', rood(await st('light.bed_light')), await st('light.bed_light'))
        await haak(False); await asyncio.sleep(.6); t('en na de opname uit', (await st('light.bed_light'))['state'] == 'off', await st('light.bed_light'))
        na = await beeld(); t('de andere weer zoals ze waren', {k: v for k, v in na.items() if k != 'light.bed_light'} == {k: v for k, v in voor.items() if k != 'light.bed_light'}, na)
        n = (await st('automation.rec_proef'))['attributes']['last_triggered']; await zet('light.bed_light', 'unavailable', {}); await asyncio.sleep(.3); await zet('light.bed_light', 'off', echt['attributes']); await asyncio.sleep(.8)
        t('lamp valt weg en komt terug zonder opname: niets', (await st('automation.rec_proef'))['attributes']['last_triggered'] == n and (await st('light.bed_light'))['state'] == 'off')
        # groep, eigen kleur en helderheid, eigen haak, oude naam
        r = await maak('rec_groep', lights=['light.groepje'], color=[255, 60, 0], brightness=40, webhook_id='tweede-studio'); t('tweede automatisering met een groep', r[0] == 200, r)
        await dienst('light/turn_on', entity_id='light.bed_light', rgb_color=[10, 200, 30], brightness=50); v2 = await beeld(['light.bed_light', 'light.kitchen_lights'])
        await haak(True, 'tweede-studio'); b = await beeld(['light.bed_light', 'light.kitchen_lights']); t('groep: elke lamp in de gekozen kleur en sterkte', all(x[0] == 'on' and x[2][0] > 220 and 40 < x[2][1] < 80 and x[3] == 102 for x in b.values()), b)
        t('de andere automatisering reageert daar niet op', (await st('light.ceiling_lights'))['attributes'].get('rgb_color') != [255, 0, 0])
        await haak(False, 'tweede-studio'); await asyncio.sleep(.5); t('groep: elke lamp terug naar haar eigen stand', await beeld(['light.bed_light', 'light.kitchen_lights']) == v2, (v2, await beeld(['light.bed_light', 'light.kitchen_lights'])))
        # rommel
        for lijf, soort in ((b'', 'application/json'), (b'[1]', 'application/json'), (b'{"recording":"nee"}', 'application/json'), (b'x=1', 'application/x-www-form-urlencoded')):
            await s.post(f'{U}/api/webhook/rec-licht', data=lijf, headers={'Content-Type': soort})
        await asyncio.sleep(.8); t('rommel zet niets rood', (await st('switch.decorative_lights'))['state'] == 'off')
        # het echte script voor Live, met een nagebootste Live, tot en met de lampen; en de Nederlandse blueprint
        for a in ('rec_proef', 'rec_groep'): await s.delete(f'{U}/api/config/automation/config/{a}', headers=h)
        r = await maak('rec_nl', 'rec-licht-nl.yaml', lights=['light.ceiling_lights', 'light.kitchen_lights']); t('Nederlandse blueprint: automatisering gemaakt', r[0] == 200, r)
        os.environ['HOME'] = str(WERK / 'thuis'); m = WERK / 'thuis/Library/Application Support/Rec-licht'; m.mkdir(parents=True); (m / 'instellingen.json').write_text(json.dumps({'home_assistant': '127.0.0.1'}))
        fw, cs = types.ModuleType('_Framework'), types.ModuleType('_Framework.ControlSurface')
        class CS(object):
            def __init__(z, c): z.c = c
            def song(z): return z.c
            def log_message(z, *m): print('      Live:', *m)
            def show_message(z, m): pass
            def update_display(z): pass
            def disconnect(z): pass
        cs.ControlSurface = CS; sys.modules.update({'_Framework': fw, '_Framework.ControlSurface': cs}); sys.path.insert(0, str(HIER.parent / 'ableton')); sys.dont_write_bytecode = True
        import RecLicht
        lied = types.SimpleNamespace(record_mode=False, is_playing=True, is_counting_in=False, tracks=[]); live = RecLicht.create_instance(lied)
        def speel(d):
            e = time.time() + d
            while time.time() < e: live.update_display(); time.sleep(.05)
        twee = ['light.ceiling_lights', 'light.kitchen_lights']; voor = await beeld(twee); await asyncio.to_thread(speel, 1); t('Live speelt: niets', await beeld(twee) == voor)
        lied.record_mode = True; await asyncio.to_thread(speel, 2); t('Live neemt op: lampen rood', all([rood(await st(e)) for e in twee]), await beeld(twee))
        lied.record_mode = False; await asyncio.to_thread(speel, 2); t('Live stopt: lampen terug', await beeld(twee) == voor, await beeld(twee))
        lied.record_mode = True; await asyncio.to_thread(speel, 2); live.disconnect(); await asyncio.sleep(1.5); t('Live gaat dicht tijdens een opname: lampen terug', await beeld(twee) == voor, await beeld(twee))
        await ws.close()
    print('ALLES GOED' if all(ok) else 'ER ZIJN FOUTEN'); return 0 if all(ok) else 1
log = open(WERK / 'hass.txt', 'w'); hass = subprocess.Popen([HASS, '-c', str(CFG)], stdout=log, stderr=subprocess.STDOUT)
try: einde = asyncio.run(main())
except BaseException: print((WERK / 'hass.txt').read_text()[-6000:]); raise
finally: hass.send_signal(signal.SIGINT); hass.wait(60)
for r in (WERK / 'hass.txt').read_text().splitlines():
    if ('ERROR' in r or 'WARNING' in r) and any(w in r for w in ('emplate', 'automation', 'scene', 'script')): print('      log:', r[:300])
sys.exit(einde)
