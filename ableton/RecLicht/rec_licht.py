# Rec-licht voor Ableton Live (10.1.13 of nieuwer, ook 11 en 12).
# Kijkt tien keer per seconde of Live echt opneemt en vertelt dat aan de app Rec-licht in de menubalk en aan de
# plugin Rec-licht. Draait de app niet, dan stuurt dit script het seintje zelf naar Home Assistant.
import errno
import json
import os
import re
import socket
import time

from _Framework.ControlSurface import ControlSurface

VERSIE = '1.4'
MIJN_POORT, APP_POORT = 47799, 47800  # enkel binnen deze computer
HERHAAL = 15.0   # seconden: zolang de opname loopt, blijven we dat herhalen aan Home Assistant
HARTSLAG = 1.0   # seconden: zo vaak hoort de app of de plugin dat we er nog zijn
STIL = 3.5       # seconden zonder teken van leven, dan is de ander weg
GEDULD = 3.0     # seconden: langer wachten we nooit op Home Assistant
KIJK = 2.0       # seconden: zo vaak kijken we of het adres gewijzigd is
BEGIN = 15.0     # seconden: zo lang krijgt de app de tijd om zich te melden
BEZIG = (errno.EAGAIN, errno.EWOULDBLOCK, errno.EINPROGRESS, errno.ENOTCONN, errno.EALREADY)


def bestanden():
    return (os.path.join(os.path.dirname(os.path.realpath(__file__)), 'instellingen.json'),  # naast dit script
            os.path.join(os.path.expanduser('~'), 'Library', 'Application Support', 'Rec-licht', 'instellingen.json'))  # van de app en de plugin


def merkteken():
    """Verandert zodra iemand de instellingen wijzigt."""
    uit = []
    for pad in bestanden():
        try:
            uit.append(os.stat(pad).st_mtime)
        except Exception:
            uit.append(None)
    return uit


def in_cijfers(st):
    """Het IP-adres van Home Assistant, of '' zolang we het niet kennen. Een naam opzoeken kan seconden duren en
    dan hapert Live. De app en de plugin doen dat in de achtergrond en zetten het antwoord in het bestand."""
    naam = st['home_assistant']
    if re.match(r'^[0-9.]+$', naam):
        return naam
    return st.get('ip') or '' if st.get('ip_van') == naam else ''


def lees_instellingen():
    st = {'home_assistant': 'homeassistant.local', 'poort': 8123, 'webhook': 'rec-licht', 'midi_overdub': True, 'aftellen': True}
    for pad in bestanden():
        try:
            with open(pad) as f:
                st.update(json.load(f))
        except Exception:
            pass  # bestaat niet, dan gelden de gewone waarden
    return st


def via_thuis(st):
    """Gaan de lampen langs Home Assistant? Philips Hue en Matter bedient de app zelf, daar kan dit script niets aan doen."""
    wegen = st.get('wegen')
    return not isinstance(wegen, list) or 'ha' in wegen


def neemt_op(song, st):
    """Geeft '' of waar de opname loopt: 'arrangement' of 'session'."""
    if song.record_mode and (song.is_playing or (st['aftellen'] and getattr(song, 'is_counting_in', False))):
        return 'arrangement'
    for spoor in song.tracks:
        try:
            plaats = spoor.playing_slot_index
            if plaats < 0:
                continue
            slot = spoor.clip_slots[plaats]
            if slot.is_recording:
                return 'session'
            if st['midi_overdub'] and slot.has_clip and slot.clip.is_midi_clip and slot.clip.is_overdubbing:
                return 'session'
        except Exception:  # groepssporen en sporen zonder clips
            continue
    return ''


def bericht(waar):
    """Wat Home Assistant moet weten. 'opname' is de naam van voor versie 1.2, die blijft meegaan."""
    return {'recording': bool(waar), 'opname': bool(waar), 'source': waar, 'from': 'live'}


class Bericht(object):
    """Een klein HTTP-bericht dat Live nooit laat wachten: per ronde een stapje verder."""

    def __init__(self, st, adres, data):
        lijf = json.dumps(data)
        self.uit = ('POST /api/webhook/%s HTTP/1.1\r\nHost: %s:%d\r\nContent-Type: application/json\r\nContent-Length: %d\r\nConnection: close\r\n\r\n%s'
                    % (st['webhook'], st['home_assistant'], st['poort'], len(lijf), lijf)).encode('utf-8')
        self.start = time.time()
        self.gelukt = None
        self.s = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
        self.s.setblocking(False)
        try:
            code = self.s.connect_ex((adres, st['poort']))
        except Exception:
            code = -1
        if code not in (0,) + BEZIG:
            self.stop(False)

    def stap(self):
        if self.gelukt is not None:
            return True
        if time.time() - self.start > GEDULD:
            return self.stop(False)
        try:
            while self.uit:
                self.uit = self.uit[self.s.send(self.uit):]
            antwoord = self.s.recv(256)
            return self.stop(b' 200 ' in antwoord)
        except (OSError, socket.error) as e:
            return False if e.errno in BEZIG else self.stop(False)

    def stop(self, gelukt):
        self.gelukt = gelukt
        try:
            self.s.close()
        except Exception:
            pass
        return True


class RecLicht(ControlSurface):
    def __init__(self, c_instance):
        super(RecLicht, self).__init__(c_instance)
        self.st, self.merk, self.gekeken = lees_instellingen(), merkteken(), 0.0
        self.gevonden, self.gezocht, self.begin = '', False, time.time()
        self.stand = ''          # wat er nu loopt, met de knop in de plugin erbij
        self.gemeld = 0.0        # laatste hartslag
        self.gepost = 0.0        # laatste keer naar Home Assistant
        self.aan_thuis = False   # wat Home Assistant van ons het laatst gehoord heeft
        self.app_tijd = 0.0
        self.plugins = {}        # adres -> laatste teken van leven
        self.knoppen = {}        # plugin -> (tijd, waar)
        self.berichten = []
        self.thuis = True
        self.geroepen = False    # "open de app" staat al onderaan in Live
        self.fout = False
        self.udp = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
        self.udp.setblocking(False)
        try:
            self.udp.bind(('127.0.0.1', MIJN_POORT))
        except Exception as e:
            self.log_message('Rec-licht: port in use, the button in the plugin does not work now:', repr(e))
        self.log_message('Rec-licht', VERSIE, 'loaded')
        self.show_message('Rec-licht OK')

    def update_display(self):
        super(RecLicht, self).update_display()
        try:
            self.ronde(time.time())
        except Exception as e:  # nooit Live in de weg zitten
            if not self.fout:
                self.fout = True
                self.log_message('Rec-licht error:', repr(e))

    def ronde(self, nu):
        nieuw = self.luister(nu)
        if nu - self.gekeken >= KIJK:
            self.kijk_instellingen(nu)
        self.knoppen = dict((k, v) for k, v in self.knoppen.items() if nu - v[0] < STIL)
        stand = neemt_op(self.song(), self.st) or (sorted(self.knoppen.values())[-1][1] if self.knoppen else '')
        if stand != self.stand:
            self.log_message('Rec-licht', 'ON (%s)' % stand if stand else 'off')
        if stand != self.stand or nieuw or nu - self.gemeld >= HARTSLAG:
            self.stand = stand
            self.meld(nu)
        app = nu - self.app_tijd < STIL
        if app or not via_thuis(self.st):
            self.aan_thuis = False  # de app doet het
            if stand and not app and not self.geroepen:
                self.show_message('Rec-licht: open de app Rec-licht, die bedient je lampen' if self.st.get('taal') == 'nl' else 'Rec-licht: open the Rec-licht app, it controls your lights')
            self.geroepen = bool(stand) and not app
        elif bool(stand) != self.aan_thuis or (stand and nu - self.gepost >= HERHAAL):
            self.stuur(nu)
        elif not stand and not self.gezocht and nu - self.begin > BEGIN and not self.adres():
            self.gezocht = True  # zonder app en plugin zoeken we de naam zelf op: hoogstens een keer, en nooit tijdens een opname
            try:
                self.gevonden = socket.gethostbyname(self.st['home_assistant'])
            except Exception:
                pass
        self.berichten = [b for b in self.berichten if not self.afgewerkt(b)]

    def kijk_instellingen(self, nu):
        self.gekeken = nu
        merk = merkteken()
        if merk != self.merk:
            self.st, self.merk, self.gevonden, self.gezocht = lees_instellingen(), merk, '', False
            self.thuis = True

    def adres(self):
        return in_cijfers(self.st) or self.gevonden

    def luister(self, nu):
        nieuw = False
        for _ in range(40):
            try:
                data, adres = self.udp.recvfrom(2048)
            except Exception:  # niets meer te lezen
                break
            try:
                m = json.loads(data.decode('utf-8'))
                van = m.get('van')
            except Exception:
                continue
            if van == 'app':
                self.app_tijd = 0.0 if m.get('weg') or not m.get('ha', True) else nu  # kan de app er niet bij, dan proberen wij het
            elif van == 'plugin':
                nieuw = nieuw or adres not in self.plugins
                self.plugins[adres] = nu
                if m.get('opname'):
                    self.knoppen[m.get('id')] = (nu, 'daw' if m.get('waar') == 'daw' else 'hand')
                else:
                    self.knoppen.pop(m.get('id'), None)
        self.plugins = dict((a, t) for a, t in self.plugins.items() if nu - t < STIL)
        return nieuw

    def meld(self, nu, weg=False):
        self.gemeld = nu
        data = {'v': 1, 'van': 'script', 'versie': VERSIE, 'opname': bool(self.stand), 'waar': self.stand, 'bron': 'Ableton Live', 'ha': self.thuis}
        if weg:
            data['weg'] = True
        data = json.dumps(data).encode('utf-8')
        for adres in [('127.0.0.1', APP_POORT)] + list(self.plugins):
            try:
                self.udp.sendto(data, adres)
            except Exception:
                pass  # de app of de plugin is er niet, dat mag

    def stuur(self, nu):
        self.gepost = nu
        self.aan_thuis = bool(self.stand)
        adres = self.adres()
        if adres and self.st['webhook']:
            self.berichten.append(Bericht(self.st, adres, bericht(self.stand)))
        elif self.thuis:
            self.thuis = False
            self.log_message('Rec-licht: the IP address of', self.st['home_assistant'], 'is not known yet, open the Rec-licht app once')

    def afgewerkt(self, b):
        klaar = b.stap()
        if klaar:
            if self.thuis and not b.gelukt:
                self.log_message('Rec-licht: Home Assistant does not answer at', self.st['home_assistant'])
            self.thuis = bool(b.gelukt)
        return klaar

    def disconnect(self):
        nu = time.time()
        self.stand = ''  # Live gaat dicht tijdens een opname: licht nog netjes uitzetten
        self.meld(nu, True)
        if self.aan_thuis:
            self.stuur(nu)
            while self.berichten and time.time() < nu + 0.6:
                self.berichten = [b for b in self.berichten if not b.stap()]
                time.sleep(0.01)
        self.udp.close()
        super(RecLicht, self).disconnect()
