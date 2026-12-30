# Laat de app haar eigen paneel openen en nameten, maakt van elke stand een schermfoto en klikt met de echte muis.
# Gebruik: proef_venster.py <app> <map voor de foto's> <muis> <soort> ...   soort = gewoon, muis of een aantal milliseconden
import os, subprocess, sys
APP, MAP, MUIS = (os.path.abspath(a) for a in sys.argv[1:4]); BIN = APP + '/Contents/MacOS/Rec-licht'; os.makedirs(MAP, exist_ok=True)
slecht = []
for soort in sys.argv[4:]:
    p = subprocess.Popen([BIN, '--venster'], stdin=subprocess.PIPE, stdout=subprocess.PIPE, text=True, env=dict(os.environ, REC_SOORT=soort))
    for r in p.stdout:
        w = r.split()
        if r.startswith('FOTO '): subprocess.run(['screencapture', '-x', '-R', ','.join(w[2:6]), '%s/venster-%s.png' % (MAP, w[1])], timeout=20)
        elif r.startswith('KLIK '): subprocess.run([MUIS] + w[1:3], timeout=20)
        elif r.startswith('ESC'): subprocess.run([MUIS, 'esc'], timeout=20)
        elif r.startswith('TYP '): subprocess.run([MUIS, 'typ'] + w[1:], timeout=20)
        elif r.startswith('ANDER'): subprocess.run(['open', '-a', 'Finder'], timeout=20)
        else: print(r, end='', flush=True); continue
        p.stdin.write('\n'); p.stdin.flush()
    if p.wait(20): slecht.append(soort)
print('SLECHT:', ' '.join(slecht) if slecht else 'niets')
sys.exit(1 if slecht else 0)
