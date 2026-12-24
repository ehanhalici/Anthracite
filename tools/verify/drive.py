#!/usr/bin/env python3
"""Drive one anthracite binary on a Xephyr (:5.0, :6.0 or :7.0) with a scripted input and take screenshots.
usage: drive.py TREE RUN STEPS DISPLAY VAULT   -> RUN/{shots/*.png,stdout.log,stderr.log,vault_after/,config_after/}
RUN must be a folder no earlier run has used: a kept unsaved copy would be restored.
Never reads the user's config: fresh HOME, ANTHRACITE_CONFIG_DIR and XDG_* under RUN.
XDOTOOL and IMPORT name the two programs."""
import os, sys, json, shutil, subprocess, time, glob
XD, IM = os.environ['XDOTOOL'], os.environ['IMPORT']
tree, run, steps_file, display, vault_src = sys.argv[1:6]
tree, run = os.path.realpath(tree), os.path.realpath(run)
W, H = 1200, 800
os.makedirs(run + '/shots')
env = {'DISPLAY': display, 'PATH': os.environ['PATH'], 'HOME': run + '/home', 'XDG_CONFIG_HOME': run + '/home/c', 'XDG_STATE_HOME': run + '/home/s',
       'XDG_CACHE_HOME': run + '/home/k', 'XDG_DATA_HOME': run + '/home/d', 'ANTHRACITE_CONFIG_DIR': run + '/config', 'LANG': 'C.UTF-8'}
for k in ('HOME', 'XDG_CONFIG_HOME', 'XDG_STATE_HOME', 'XDG_CACHE_HOME', 'XDG_DATA_HOME'): os.makedirs(env[k])
assert env['DISPLAY'] in (':5.0', ':6.0', ':7.0')
# the settings page shows the start of the vault path: it must look the same in every run and checkout,
# so the part that tells runs apart comes after the cut
root = '/tmp/anthracite_verify_' + 'v' * 110
vault_home = f'{root}/{os.path.basename(os.path.dirname(run))}_{os.path.basename(run)}_{os.getpid()}'
shutil.copytree(vault_src, vault_home + '/vault')
os.makedirs(run + '/config/v_0')
json.dump({'autosave_enabled': 0}, open(run + '/config/config.json', 'w'))
v = vault_home + '/vault'
json.dump({'active_vault': v, 'vaults': [{'path': v, 'name': 'vault', 'conf_dir': 'v_0'}]}, open(run + '/config/vaults.json', 'w'))
json.dump({'viewmode': 1, 'split': 0, 'active': 0, 'right_active': 0, 'sidebar_open': 1, 'tabs': [{'path': v + '/welcome.md', 'scroll': 0, 'pane': 0}],
           'tab_count': 1, 'open_dirs': []}, open(run + '/config/v_0/session.json', 'w'))
def xd(*a): return subprocess.run([XD, *a], env=env, capture_output=True, text=True)
out = open(run + '/stdout.log', 'w'); err = open(run + '/stderr.log', 'w')
t0 = time.time()
p = subprocess.Popen([tree + '/build/anthracite', v], env=env, cwd=tree, stdout=out, stderr=err)
win = None
for _ in range(100):
    time.sleep(0.2)
    r = xd('search', '--onlyvisible', '--name', '^Anthracite$').stdout.split()
    if r: win = r[-1]; break
if not win: print('NO WINDOW'); p.kill(); sys.exit(2)
xd('windowsize', '--sync', win, str(W), str(H)); xd('windowmove', win, '0', '0'); xd('windowfocus', win)
time.sleep(2.0)
n = 0
def shot(name):
    global n
    n += 1
    subprocess.run([IM, '-window', 'root', '-crop', f'{W}x{H}+0+0', '+repage', f'{run}/shots/{n:02d}_{name}.png'], env=env)
def click(x, y, b='1'): xd('mousemove', '--sync', str(x), str(y)); time.sleep(0.15); xd('click', b)
for line in open(steps_file):
    line = line.rstrip('\n')
    if not line or line.startswith('#'): continue
    op, _, arg = line.partition(' ')
    if op == 'shot': time.sleep(1.2); shot(arg)
    elif op == 'key': xd('key', '--delay', '60', *arg.split()); time.sleep(0.4)
    elif op == 'type': xd('type', '--delay', '60', arg); time.sleep(0.4)
    elif op == 'click': x, y = arg.split(); click(x, y); time.sleep(0.4)
    elif op == 'rclick': x, y = arg.split(); click(x, y, '3'); time.sleep(0.4)
    elif op == 'dclick': x, y = arg.split(); xd('mousemove', '--sync', x, y); xd('click', '--repeat', '2', '--delay', '80', '1'); time.sleep(0.4)
    elif op == 'move': x, y = arg.split(); xd('mousemove', '--sync', x, y); time.sleep(0.3)
    elif op == 'wheel':  # wheel DIR COUNT [X Y]
        a = arg.split(); b = '5' if a[0] == 'down' else '4'
        if len(a) > 2: xd('mousemove', '--sync', a[2], a[3]); time.sleep(0.2)
        for _ in range(int(a[1])): xd('click', b); time.sleep(0.05)
        time.sleep(0.4)
    elif op == 'ctrlwheel':
        a = arg.split(); b = '5' if a[0] == 'down' else '4'
        xd('keydown', 'ctrl')
        for _ in range(int(a[1])): xd('click', b); time.sleep(0.05)
        xd('keyup', 'ctrl'); time.sleep(0.4)
    elif op == 'drag':
        x1, y1, x2, y2 = arg.split()
        xd('mousemove', '--sync', x1, y1); xd('mousedown', '1'); time.sleep(0.2)
        for i in range(1, 11):
            xd('mousemove', str(int(x1) + (int(x2) - int(x1)) * i // 10), str(int(y1) + (int(y2) - int(y1)) * i // 10)); time.sleep(0.05)
        time.sleep(0.2); xd('mouseup', '1'); time.sleep(0.4)
    elif op == 'sleep': time.sleep(float(arg))
    else: print('bad op', line)
time.sleep(0.5)
alive = p.poll() is None
if alive: p.terminate()
try: p.wait(timeout=10)
except subprocess.TimeoutExpired: p.kill(); p.wait()
out.close(); err.close()
shutil.move(v, run + '/vault_after'); os.rmdir(vault_home)
shutil.copytree(run + '/config', run + '/config_after')
print(json.dumps({'run': run, 'win': win, 'alive_at_end': alive, 'rc': p.returncode, 'shots': n, 'secs': round(time.time() - t0, 1)}))
