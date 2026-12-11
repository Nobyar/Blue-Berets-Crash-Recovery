# Launch the web build in WebKit (the engine under Safari and every iPhone browser) and watch it, headless.
# Playwright's own WebKit can't be downloaded in the cloud, so this drives Ubuntu's WebKitGTK instead:
#   apt-get install -y gir1.2-webkit-6.0 python3-gi xvfb
#   serve the build (e.g. docs/godot) on a port, then
#   xvfb-run -a -s "-screen 0 1280x800x24" /usr/bin/python3.12 godot/tools/webkit_test.py http://localhost:<port>/index.html
# It sends an iPhone user agent, logs the page's console, the loader state every 5 s and "WEB PROCESS TERMINATED" if
# the page crashes. Env: W/H viewport (844x390), TOTAL seconds, OUT shot prefix, STEPS JSON [[sec, "js"|"SHOT:name"], ...]
# e.g. STEPS='[[22,"document.getElementById(\"go\").click(); 1"],[30,"SHOT:menu"]]'. Use the system python (gi).
import sys, os, json, time
import gi
gi.require_version('Gtk', '4.0'); gi.require_version('WebKit', '6.0')
from gi.repository import Gtk, WebKit, GLib, Gdk
url = sys.argv[1]; W = int(os.environ.get('W', 844)); H = int(os.environ.get('H', 390)); OUT = os.environ.get('OUT', '/tmp/wk/shot')
steps = json.loads(os.environ.get('STEPS', '[]'))  # [[t_seconds, js], ...]
TOTAL = float(os.environ.get('TOTAL', 90))
UA = os.environ.get('UA', 'Mozilla/5.0 (iPhone; CPU iPhone OS 18_5 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.5 Mobile/15E148 Safari/604.1')
t0 = time.time()
def log(*a): print('%6.1f' % (time.time() - t0), *a, flush=True)
app = Gtk.Application(application_id='bb.wk')
def act(app):
    win = Gtk.ApplicationWindow(application=app); win.set_default_size(W, H)
    s = WebKit.Settings(); s.set_enable_write_console_messages_to_stdout(True); s.set_user_agent(UA)
    s.set_enable_webgl(True); s.set_hardware_acceleration_policy(WebKit.HardwareAccelerationPolicy.ALWAYS)
    s.set_enable_developer_extras(True)
    v = WebKit.WebView(settings=s); win.set_child(v); win.present()
    v.connect('web-process-terminated', lambda w, r: log('WEB PROCESS TERMINATED', r))
    def lc(w, ev):
        log('load', ev.value_name)
    v.connect('load-changed', lc)
    v.load_uri(url)
    def ev(js, tag):
        def done(o, res):
            try:
                r = o.evaluate_javascript_finish(res); log(tag, r.to_string() if r else None)
            except Exception as e: log(tag, 'ERR', e)
        v.evaluate_javascript(js, -1, None, None, None, done)
    def snap(name):
        def done(o, res):
            try: o.get_snapshot_finish(res).save_to_png(OUT + '_' + name + '.png'); log('shot', name)
            except Exception as e: log('shot ERR', e)
        v.get_snapshot(WebKit.SnapshotRegion.VISIBLE, WebKit.SnapshotOptions.NONE, None, done)
    STATE = "JSON.stringify({ld:(document.getElementById('ld')||{className:'GONE'}).className, crash:(document.getElementById('crash')||{}).className, crashtxt:(document.getElementById('crashd')||{}).textContent, stl:(document.getElementById('stl')||{}).textContent, str:(document.getElementById('str')||{}).textContent, err:(document.getElementById('err')||{}).textContent, mode:window.bbUfoMode, w:innerWidth, h:innerHeight, dpr:devicePixelRatio, cw:(document.getElementById('canvas')||{}).width})"
    for (t, js) in steps:
        if js.startswith('SHOT:'): GLib.timeout_add(int(t*1000), lambda n=js[5:]: (snap(n), False)[1])
        else: GLib.timeout_add(int(t*1000), lambda j=js: (ev(j, 'js'), False)[1])
    def tick():
        ev(STATE, 'state'); return True
    GLib.timeout_add(5000, tick)
    GLib.timeout_add(int(TOTAL*1000), lambda: (snap('end'), GLib.timeout_add(1500, lambda: app.quit()), False)[2])
app.connect('activate', act); app.run([])
