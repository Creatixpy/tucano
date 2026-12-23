"""Exercise the public chat UI of a disposable, offline test server on a fresh emulator."""
import os, re, subprocess, sys, time
from pathlib import Path
from xml.etree import ElementTree

def adb(*args):
    return subprocess.run(['adb', *map(str,args)], stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, timeout=15).stdout

def view():
    try:
        adb('shell','uiautomator','dump','/sdcard/screen.xml')
        return [(n.get('text') or n.get('content-desc') or '', [int(x) for x in re.findall(r'\d+', n.get('bounds', ''))]) for n in ElementTree.fromstring(adb('exec-out','cat','/sdcard/screen.xml')).iter('node')]
    except (ElementTree.ParseError, subprocess.TimeoutExpired):
        return []

def shot(name):
    time.sleep(.6)
    Path('proof-images', name+'.png').write_bytes(adb('exec-out','screencap','-p'))

def tap(rows, *labels):
    for label in labels:
        for t, xy in rows:
            if len(xy)!=4 or not re.fullmatch(label,t.strip(),re.I): continue
            x0,y0,x1,y1=xy
            adb('shell','input','tap',(x0+x1)//2,(y0+y1)//2)
            print('Tapped', label, flush=True)
            time.sleep(1)
            return True
    return False

def includes(rows, substring):
    return any(substring.lower() in t.lower() for t,_ in rows)

def wait_for(label, seconds=22):
    until=time.monotonic()+seconds
    while time.monotonic()<until:
        rows=view()
        if includes(rows,label): return rows
    shot('missing')
    raise RuntimeError('Missing '+label)

deadline=time.monotonic()+150
while time.monotonic()<deadline:
    rows=view()
    if includes(rows,'release review together') and not includes(rows,'Needs you') and not includes(rows,'Activity'): break
    if tap(rows,'Connect','Deal, continue','Skip','Continue','Get started'): continue
    if includes(rows,'planning') and tap(rows,'#?planning(,.*)?'): continue
    if tap(rows,'Chats(,.*)?'): continue
    time.sleep(.7)
else:
    shot('onboarding')
    raise RuntimeError('The planning conversation did not open')
if Path('mobile/fixtures/decisions.json').exists():
    wait_for('Review proposal')
    if os.environ.get('DEMO_ARCHIVE'):
        adb('shell','input','swipe',490,1550,490,470,550)
        time.sleep(1.5)
    time.sleep(1.5)
shot('chat')
print('Opened the planning conversation.')
if not Path('mobile/fixtures/decisions.json').exists():
    print('Baseline captured')
    sys.exit()
import json, sqlite3

demo=json.loads((Path(os.environ['RUNNER_TEMP'])/'demo.json').read_text())
db=sqlite3.connect('file:'+demo['home']+'/tucano.db?mode=ro',uri=True)
def has_channel():
    return bool(db.execute("SELECT 1 FROM conversations WHERE name='release'").fetchone())

def wait_db(predicate):
    for _ in range(40):
        if predicate():return
        time.sleep(.3)
    shot('did-not-save')
    raise RuntimeError('The server did not record the requested decision.')

def press(label):
    rows=wait_for(label)
    if not tap(list(reversed(rows)), label):
        shot('missing')
        raise RuntimeError('Could not press '+label)

def scroll_up():
    adb('shell','input','swipe',500,460,500,1670,480)
    time.sleep(1)

press('Review proposal')
wait_for('Apply')
shot('proposal')
assert not has_channel()
press('Apply')
wait_db(has_channel)
wait_for('Applied')
shot('applied')
press('Review proposal')
press('Undo')
wait_db(lambda:not has_channel())
wait_for('Undone')
shot('undone')
for _ in range(3):
    if includes(view(),'Ask before each use'):break
    scroll_up()
shot('access')
press('Ask before each use')
wait_db(lambda:db.execute("SELECT state FROM approvals WHERE id='permission'").fetchone()[0]=='approved')
wait_db(lambda:'issues' in str(db.execute("SELECT ask_first FROM agents WHERE handle='lia'").fetchone()[0]))
wait_for('approved')
shot('approved')
print('Applied the channel, undid it, and granted access with confirmation for each use.')

if os.environ.get('DEMO_ARCHIVE'):
    for _ in range(4):
        if includes(view(),'retire the old test agent'):break
        scroll_up()
    wait_for('retire the old test agent')
    shot('history')
    press('Review proposal')
    press('Apply')
    wait_for('Confirm')
    def archived():
        return bool(db.execute("SELECT archived FROM agents WHERE handle='theo'").fetchone()[0])
    assert not archived()
    shot('confirm')
    press('Cancel')
    wait_for('Apply')
    assert not archived()
    press('Apply')
    press('Confirm')
    wait_db(archived)
    wait_for('Applied')
    print('Confirmed the archive only after first cancelling, then confirming it.')
    for _ in range(4):
        if includes(view(),'retire the old test agent'):break
        scroll_up()
    press('Review proposal')
    press('Undo')
    wait_db(lambda:not archived())
    wait_for('Undone')
    print('Confirmed the original agent is active again.')
