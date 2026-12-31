# Laat de app haar eigen paneel openen en nameten, maakt van elke stand een schermfoto en klikt met de echte muis.
# Gebruik: proef_venster.py <app> <map voor de foto's> <muis> <soort> ...   soort = gewoon, muis of een aantal milliseconden
import os, subprocess, sys
def draai(app, foto, muis, soort, omgeving={}, antwoord={}):
    """Eén keer het venster openen. foto: de map voor de schermfoto's, of leeg. antwoord: wat we zeggen of doen als de app daarom vraagt. Geeft True als de app zelf zegt dat alles goed is."""
    laatst = ''
    bin, foto, muis = os.path.abspath(app) + '/Contents/MacOS/Rec-licht', foto and os.path.abspath(foto), os.path.abspath(muis)
    if foto: os.makedirs(foto, exist_ok=True)
    p = subprocess.Popen([bin, '--venster'], stdin=subprocess.PIPE, stdout=subprocess.PIPE, text=True, env=dict(os.environ, REC_SOORT=soort, **omgeving))
    for r in p.stdout:
        w = r.split(); a = ''
        if r.startswith('FOTO '):
            if foto: subprocess.run(['screencapture', '-x', '-R', ','.join(w[2:6]), '%s/venster-%s.png' % (foto, w[1])], timeout=20)
        elif r.startswith('KLIK '): subprocess.run([muis] + w[1:3], timeout=20)
        elif r.startswith('ESC'): subprocess.run([muis, 'esc'], timeout=20)
        elif r.startswith('TYP '): subprocess.run([muis, 'typ'] + w[1:], timeout=20)
        elif r.startswith('ANDER'): subprocess.run(['open', '-a', 'Finder'], timeout=20)
        elif w and w[0] in antwoord: a = antwoord[w[0]]() or ''
        else: print(r, end='', flush=True); laatst = r.strip(); continue
        p.stdin.write(a + '\n'); p.stdin.flush()
    return p.wait(20) == 0 and laatst == 'ALLES GOED'
if __name__ == '__main__':
    sys.dont_write_bytecode = True; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__))); import nep_hue
    brug = nep_hue.Brug(adres='0.0.0.0'); brug.meld()
    slecht = [s for s in sys.argv[4:] if not draai(*sys.argv[1:4], s, {'REC_HUE': '127.0.0.1:%d' % brug.poort}, {'KNOP': brug.druk, 'ROOD': lambda: ' '.join(sorted(brug.rood()))})]
    brug.stop(); print('SLECHT:', ' '.join(slecht) if slecht else 'niets'); sys.exit(1 if slecht else 0)
