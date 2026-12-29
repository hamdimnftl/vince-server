#!/bin/sh
# Redmi 5 Plus sunucu kurulumu. Telefonda root olarak calistirin: sh vince-panel-kur.sh
set -e
[ "$(id -u)" = 0 ] || { echo "Root gerekli. Once 'pkexec sh' yazin, # isareti gelince betigi tekrar calistirin."; exit 1; }
sor(){ printf '%s [e/H]: ' "$1"; read -r a; [ "$a" = e ]; }
grep -q 'xiaomi,vince' /proc/device-tree/compatible || { echo "Bu betik yalnizca Redmi 5 Plus (vince) icindir."; exit 1; }
if [ ! -e /sys/class/power_supply/qcom-smbchg-usb/charge_behaviour ]; then
  A=$(ls "$(dirname "$0")"/linux-postmarketos-qcom-msm8953-*.apk 2>/dev/null | tail -n 1)
  [ -n "$A" ] || { echo "Kernelde sarj yamasi yok. Yamali .apk dosyasini betigin yanina koyun (README)."; exit 1; }
  printf 'Yamali kernel kurulsun mu: %s [e/H]: ' "$A"; read -r a; [ "$a" = e ] || exit 1
  apk add --allow-untrusted "$A"
  echo "Kernel kuruldu. 'reboot' yazin, sonra bu betigi tekrar calistirin."; exit 0
fi
U=$(awk -F: '$3>=10000 && $3<60000{print $1; exit}' /etc/passwd)
[ -n "$U" ] || { echo "Normal kullanici bulunamadi."; exit 1; }
if ! nslookup dl-cdn.alpinelinux.org >/dev/null 2>&1; then
  printf 'WiFi agi adi: '; read -r W; nmcli --ask device wifi connect "$W"; sleep 5
fi
apk add python3 bluez bluez-openrc modemmanager modemmanager-openrc networkmanager-wwan
rc-update del modemmanager default 2>/dev/null || true
rc-update add rmtfs default || true
cat > /etc/local.d/modem.start <<'EOF'
#!/bin/sh
( sleep 60
  for i in 1 2 3; do
    mmcli -L | grep -q Modem/ && exit 0
    pkill -x ModemManager; sleep 3; udevadm trigger; mmcli -L >/dev/null; sleep 40
  done
) >/dev/null 2>&1 &
EOF
chmod +x /etc/local.d/modem.start
rc-update add local default || true
rm -f /etc/local.d/sarj.start
nmcli -g NAME connection show | grep -qx mobil || nmcli connection add type gsm ifname qrtr0 con-name mobil apn internet connection.autoconnect no ipv4.route-metric 900 ipv6.route-metric 900 || true
rc-update add bluetooth default
sed -i '/^#\? *AutoEnable *=/d' /etc/bluetooth/main.conf
grep -q '^\[Policy\]' /etc/bluetooth/main.conf || printf '\n[Policy]\n' >> /etc/bluetooth/main.conf
sed -i '/^\[Policy\]/a AutoEnable=false' /etc/bluetooth/main.conf
rc-service bluetooth restart || true
rc-service bluetooth start || true
if [ ! -s /etc/panel.pass ]; then
printf 'Panel icin yeni parola: '; read -r P
[ ${#P} -ge 4 ] || { echo "En az 4 karakter olmali."; exit 1; }
( umask 077; printf '%s' "$P" > /etc/panel.pass )
fi
[ -s /etc/vince.ntfy ] || ( umask 077; echo "vince-$(head -c 9 /dev/urandom | od -An -tx1 | tr -d ' \n')" > /etc/vince.ntfy )
[ -f /etc/sarj.conf ] || printf 'ALT=40\nUST=60\nMOD=oto\n' > /etc/sarj.conf

cat > /usr/local/bin/sarj <<'EOF'
#!/bin/sh
B=/sys/class/power_supply/qcom-battery
C=/sys/class/power_supply/qcom-smbchg-usb/charge_behaviour
log(){ echo "$(date '+%d.%m %H:%M') $*" >> /var/log/sarj.log; }
last=; plug=; weak=0
while true; do
  ALT=40; UST=60; MOD=oto; [ -f /etc/sarj.conf ] && . /etc/sarj.conf
  c=$(cat $B/capacity); t=$(cat $B/temp); v=$(cat $B/voltage_now)
  now=$(sed 's/.*\[\(.*\)\].*/\1/' $C); new=$now
  if [ "${t:-0}" -ge 450 ]; then new=inhibit-charge
  elif [ "$MOD" = dolu ]; then
    new=auto
    [ "${c:-0}" -ge 100 ] && sed -i 's/^MOD=.*/MOD=oto/' /etc/sarj.conf
  elif [ -z "$c" ] || [ "$c" -le "$ALT" ] || { [ "${v:-4000000}" -le 3500000 ] && [ "${v:-0}" -gt 2000000 ]; }; then new=auto
  elif [ "$c" -ge "$UST" ]; then new=inhibit-charge
  fi
  [ "$new" != "$now" ] && echo $new > $C
  u=$(cat /sys/class/power_supply/qcom-smbchg-usb/online)
  if [ "$u" != "$plug" ]; then
    if [ "$u" = 1 ]; then log "yuzde=$c -> takildi"; elif [ -n "$plug" ]; then log "yuzde=$c -> cikarildi"; fi
    plug=$u
  fi
  [ "$new" != "$last" ] && log "yuzde=$c -> $new"
  last=$new
  if [ "$u" = 1 ] && [ "$new" = auto ] && [ "$(cat $B/current_now)" -lt -50000 ]; then
    weak=$((weak+1)); [ $weak -eq 6 ] && log "yuzde=$c -> zayif"
  else weak=0; fi
  sleep 20
done
EOF

cat > /usr/local/bin/panel.py <<'EOF'
import signal,urllib.request,urllib.parse,struct,base64,glob,hmac,json,os,re,shutil,subprocess as sp,threading,time,collections
from http.server import ThreadingHTTPServer,BaseHTTPRequestHandler
B='/sys/class/power_supply/qcom-battery/';U='/sys/class/power_supply/qcom-smbchg-usb/'
PW=open('/etc/panel.pass').read()
H=collections.deque(maxlen=1440)
def rd(p):
    try: return open(p).read().strip()
    except OSError: return ''
def num(p):
    try: return int(rd(p))
    except ValueError: return 0
def run(*a):
    try: return sp.run(a,capture_output=True,text=True,timeout=20).stdout
    except Exception: return ''
def put(p,v):
    try:
        with open(p,'w') as f: f.write(str(v))
    except OSError: pass
def screen(on=None):
    for d in glob.glob('/sys/class/backlight/*'):
        if on is not None:
            if on:
                put('/sys/class/graphics/fb0/blank',0)
                if num(d+'/brightness')<1: put(d+'/brightness',max(1,num(d+'/max_brightness')//2))
            put(d+'/bl_power',0 if on else 4)
        return rd(d+'/bl_power')=='0'
def conf():
    return dict(l.split('=',1) for l in rd('/etc/sarj.conf').split() if '=' in l)
HF='/var/lib/vince-hist.json'
try: H.extend(json.load(open(HF)))
except Exception: pass
def save(*a):
    with open(HF+'.tmp','w') as f: json.dump(list(H),f)
    os.replace(HF+'.tmp',HF)
    if a: os._exit(0)
signal.signal(signal.SIGTERM,save)
def sample():
    n=0
    while True:
        chg=int(num(U+'online')==1 and num(B+'current_now')>20000)
        H.append([int(time.time()),num(B+'capacity'),num(B+'voltage_now')/1e6,watt(),num(B+'temp')/10,chg,num(U+'online')])
        n+=1
        if n%120==0: save()
        time.sleep(60)
PF='/etc/vince.profile'
def pol(): return sorted(glob.glob('/sys/devices/system/cpu/cpufreq/policy*'))
def cpu():
    p=pol()
    return dict(mhz=[num(d+'/scaling_cur_freq')//1000 for d in sorted(glob.glob('/sys/devices/system/cpu/cpu[0-9]*/cpufreq'))],
      gov=rd(p[0]+'/scaling_governor') if p else '',max=num(p[0]+'/scaling_max_freq')//1000 if p else 0,prof=rd(PF) or 'denge',ok=bool(p))
def profile(n):
    for d in pol():
        av=rd(d+'/scaling_available_governors').split()
        hi=num(d+'/cpuinfo_max_freq'); lo=num(d+'/cpuinfo_min_freq')
        want=['performance'] if n=='hiz' else ['schedutil','ondemand','conservative']
        g=next((x for x in want if x in av),None)
        if g: open(d+'/scaling_governor','w').write(g)
        cap=hi
        if n=='tasarruf':
            fr=[int(x) for x in rd(d+'/scaling_available_frequencies').split()]
            cap=max([x for x in fr if x<=hi*0.65],default=max(lo,int(hi*0.65)))
        open(d+'/scaling_max_freq','w').write(str(cap))
    open(PF,'w').write(n)
def state():
    du=shutil.disk_usage('/')
    m={l.split(':')[0]:int(l.split()[1]) for l in open('/proc/meminfo')}
    wifi=[l.rsplit(':',2) for l in run('nmcli','-t','-e','no','-f','SSID,SIGNAL,IN-USE','dev','wifi','list').splitlines()]
    return dict(mob=mobile(),topic=rd(NF),freq=cpu(),sv=[[n,'started' in run('rc-service',n,'status')] for n in SV],btd=btdevs(),live=list(L),procs=procs(),light=light(),cpu=cputemp(),pct=num(B+'capacity'),status=rd(B+'status'),ma=num(B+'current_now')//1000,
      volt=num(B+'voltage_now')/1e6,temp=num(B+'temp')/10,usb=num(U+'online'),
      mode=rd(U+'charge_behaviour'),conf=conf(),
      service=bool(run('pgrep','-f','/usr/local/bin/sarj')),
      log=rd('/var/log/sarj.log').splitlines()[-8:],hist=list(H),
      ram=mem(),cores=CORES,w=watt(),free=round(du.free/1e9,1),
      disk=[round(du.used/1e9,1),round(du.total/1e9,1)],load=rd('/proc/loadavg').split()[0],
      up=int(float(rd('/proc/uptime').split()[0]))//60,
      ip=run('ip','-4','-br','addr','show','wlan0').split()[2:3],
      wifi=[w for w in wifi if len(w)==3 and w[0]][:10],
      bt='Powered: yes' in run('timeout','3','bluetoothctl','show'),
      screen=screen(),
      docker=dock())

def btlist(*k):
    return [l.split(' ',2)[1:] for l in run('timeout','4','bluetoothctl','devices',*k).splitlines() if l.startswith('Device ')]
def btdevs():
    con={x[0] for x in btlist('Connected')}; par={x[0] for x in btlist('Paired')}
    return [[x[0],x[-1],x[0] in par,x[0] in con] for x in btlist()][:20]
SV=['sshd','docker','bluetooth','sarj']
def dock():
    out=[]; net=run('ss','-lntpH').splitlines()
    for l in run('docker','ps','-a','--no-trunc','--format','{{.Names}}|{{.State}}|{{.ID}}|{{.Status}}|{{.Ports}}|{{.Networks}}').splitlines():
        n,st,cid,info,ports,nw=(l.split('|')+['']*6)[:6]
        pl=set(re.findall(r':([0-9]+)->',ports))
        if nw=='host':
            for x in net:
                for pid in re.findall(r'pid=([0-9]+)',x):
                    if cid in rd(f'/proc/{pid}/cgroup'): pl.add(x.split()[3].rsplit(':',1)[1])
        out.append([n,st,info,sorted(pl,key=int)])
    return out
NF='/etc/vince.ntfy'
def notify(m):
    try:
        urllib.request.urlopen(urllib.request.Request('https://ntfy.sh/'+rd(NF),data=m.encode(),headers={'Title':'Vince'}),timeout=15); return True
    except Exception: return False
def running():
    return set(run('docker','ps','--format','{{.Names}}').split())
def alerts():
    sent=set(); seen=set(); miss={}; boot=False
    while True:
        time.sleep(60)
        if not boot: boot=notify('Telefon ve panel acildi.')
        pct=num(B+'capacity'); temp=num(B+'temp')/10; free=shutil.disk_usage('/').free/1e9; usb=num(U+'online'); up=running()
        if run('docker','info','--format','ok').strip()=='ok':
            seen.update(up)
            for n in seen: miss[n]=0 if n in up else miss.get(n,0)+1
        checks={'pil':(pct<=20 and num(B+'current_now')<=0,f'Pil %{pct}, doluyor gorunmuyor.'),
          'isi':(temp>=45,f'Batarya sicak: {temp} C'),
          'disk':(free<10,f'Bos disk {free:.1f} GB'),
          'fis':(not usb,f'Adaptor cikti ya da elektrik kesildi. Pil %{pct}')}
        for n,k in miss.items(): checks['c:'+n]=(k>=3,'Konteyner calismiyor: '+n)
        for key,(bad,msg) in checks.items():
            if bad and key not in sent and notify(msg): sent.add(key)
            elif not bad and key in sent and notify({'pil':f'Pil uyarisi gecti, pil %{pct}','isi':'Sicaklik normale dondu','disk':'Disk alani yeterli','fis':'Adaptor yeniden bagli'}.get(key,'Konteyner yeniden calisiyor: '+key[2:])): sent.discard(key)
def mobile():
    k={}
    for l in run('mmcli','-m','any','-K').splitlines():
        a,_,b=l.partition(':'); k[a.strip()]=b.strip()
    on='mobil' in run('nmcli','-g','NAME','connection','show','--active').split()
    i=run('nmcli','-g','GENERAL.IP-IFACE','device','show','qrtr0').strip() if on else ''
    st=f'/sys/class/net/{i}/statistics/'
    return dict(found=bool(k),on=on,state=k.get('modem.generic.state',''),op=k.get('modem.3gpp.operator-name',''),
      sig=k.get('modem.generic.signal-quality.value',''),reg=k.get('modem.3gpp.registration-state',''),
      tech=k.get('modem.generic.access-technologies.value[1]',''),apn=run('nmcli','-g','gsm.apn','connection','show','mobil').strip(),
      mb=round((num(st+'rx_bytes')+num(st+'tx_bytes'))/1e6,2) if i else 0)
def slow(*a):
    try:
        r=sp.run(a,capture_output=True,text=True,timeout=90)
        return '' if r.returncode==0 else (r.stderr or r.stdout).strip()[-200:]
    except Exception as x: return str(x)
def wifi(n,pw):
    if not n or n.startswith('-') or len(n)>32: return 'Gecersiz ag adi'
    old=[l[:-len(':802-11-wireless')] for l in run('nmcli','-t','-e','no','-f','NAME,TYPE','connection','show','--active').splitlines() if l.endswith(':802-11-wireless')]
    saved=n in run('nmcli','-g','NAME','connection','show').splitlines()
    if saved and not pw: err=slow('nmcli','connection','up','id',n)
    else: err=slow('nmcli','device','wifi','connect',n,*(['password',pw] if pw else []))
    if not err: return 'Tamam'
    if not saved: slow('nmcli','connection','delete','id',n)
    if old: slow('nmcli','connection','up','id',old[0])
    return 'Baglanilamadi: '+err
def card():
    return run('qmicli','-d','qrtr://0','--uim-get-card-status')
def sim():
    slow('nmcli','connection','down','mobil')
    slow('rc-service','msm-modem-uim-selection','restart'); time.sleep(10)
    c=card()
    if "Application state: 'ready'" not in c:
        m=re.search(r"Slot \[1\]:.*?Application ID:\s*([0-9A-F:]+)",c,re.S)
        if not m: return 'SIM kart gorulmuyor'
        slow('qmicli','-d','qrtr://0','--uim-change-provisioning-session=session-type=primary-gw-provisioning,activate=yes,slot=1,aid='+m.group(1))
        time.sleep(5)
        if "Application state: 'ready'" not in card(): return 'SIM hazir olmadi, yeniden baslatmayi deneyin'
    run('pkill','-x','ModemManager'); time.sleep(3); run('mmcli','-L'); time.sleep(30)
    return 'Tamam'
def act(d):
    a=d.get('a')
    if a=='prof' and d.get('n') in('tasarruf','denge','hiz'):
        profile(d['n']); return 'Tamam'
    if a=='svcstop' and d.get('n') in('docker','bluetooth'):
        run('rc-service',d['n'],'stop' if d.get('on') else 'start'); return 'Tamam'
    if a=='limits':
        lo,hi=int(d['lo']),int(d['hi'])
        if not (20<=lo<hi<=90 and hi-lo>=5): return 'Sinirlar 20-90 arasi, fark en az 5 olmali'
        open('/etc/sarj.conf','w').write(f'ALT={lo}\nUST={hi}\nMOD=oto\n')
    elif a in('dolu','oto'):
        c=conf(); open('/etc/sarj.conf','w').write(f"ALT={c.get('ALT',40)}\nUST={c.get('UST',60)}\nMOD={a}\n")
    elif a=='scan': run('timeout','12','bluetoothctl','--timeout','8','scan','on')
    elif a=='btdev' and d.get('op') in('pair','connect','disconnect','remove') and re.fullmatch(r'[0-9A-F:]{17}',d.get('m','')):
        o=run('timeout','18','bluetoothctl','--agent','NoInputNoOutput',d['op'],d['m'])
        if 'successful' not in o and 'has been removed' not in o: return 'Bluetooth: '+(o.strip().splitlines() or ['yanit yok'])[-1]
        if d['op']=='pair': run('timeout','4','bluetoothctl','trust',d['m'])
    elif a=='svc' and d.get('n') in SV: run('rc-service',d['n'],'restart')
    elif a=='klog': return run('dmesg')[-4000:] or 'Kayit yok'
    elif a=='ntfy': return 'Tamam' if notify('Deneme bildirimi') else 'Bildirim gonderilemedi'
    elif a=='data':
        if not d.get('on'): return slow('nmcli','connection','down','mobil') or 'Tamam'
        err=slow('nmcli','connection','up','mobil')
        if err: return err
        i=run('nmcli','-g','GENERAL.IP-IFACE','device','show','qrtr0').strip()
        if i and 'default' not in run('ip','route','show','dev',i): return slow('ip','route','add','default','dev',i,'metric','900') or 'Tamam'
    elif a=='modem':
        if d.get('on'): return slow('mmcli','-m','any','--enable') or 'Tamam'
        slow('nmcli','connection','down','mobil'); return slow('mmcli','-m','any','--disable') or 'Tamam'
    elif a=='apn':
        if not re.fullmatch(r'[A-Za-z0-9._-]{1,60}',d.get('v','')): return 'Gecersiz APN'
        return slow('nmcli','connection','modify','mobil','gsm.apn',d['v']) or 'Tamam'
    elif a=='wifi': return wifi(d.get('n',''),d.get('p',''))
    elif a=='sim': return sim()
    elif a=='light': light(d['v'])
    elif a=='mkdir':
        p=safe(d['p']); os.mkdir(p); os.chown(p,UID,GID)
    elif a=='rm':
        p=safe(d['p'])
        if p==ROOT: return 'Ana klasor silinemez'
        shutil.rmtree(p) if os.path.isdir(p) else os.remove(p)
    elif a=='mv':
        p=safe(d['p']); n=d['n']
        if p==ROOT or '/' in n or n in('','.','..'): return 'Gecersiz ad'
        q=os.path.join(os.path.dirname(p),n)
        if os.path.lexists(q): return 'Bu ad zaten var'
        os.rename(p,q)
    elif a=='stats':
        return re.sub(r' / [^\n]*','',run('docker','stats','--no-stream','--format','{{.Name}}: CPU {{.CPUPerc}}, RAM {{.MemUsage}}')) or 'Calisan konteyner yok'
    elif a=='screen': screen(not screen())
    elif a=='bt':
        run('rc-service','bluetooth','start'); run('timeout','5','bluetoothctl','power','off' if d.get('on') else 'on'); time.sleep(1)
        if ('Powered: yes' in run('timeout','3','bluetoothctl','show'))==bool(d.get('on')): return 'Bluetooth degistirilemedi'
    elif a=='docker' and d.get('op') in('start','stop','restart') and re.fullmatch(r'[\w][\w.-]*',d.get('n','')):
        try: r=sp.run(['docker',d['op'],d['n']],capture_output=True,text=True,timeout=90)
        except Exception as x: return 'Docker: '+str(x)
        if r.returncode: return 'Docker: '+r.stderr.strip()[-200:]
    elif a in('reboot','poweroff'): sp.Popen([a])
    else: return 'Bilinmeyen islem'
    return 'Tamam'
ROOT='/home/__USER__'
import pwd
UID,GID=pwd.getpwnam('__USER__')[2:4]
L=collections.deque(maxlen=360)
def cputemp():
    v=[num(d+'/temp') for d in glob.glob('/sys/class/thermal/thermal_zone*') if 'cpu' in rd(d+'/type')]
    return max(v,default=0)/1000
def mem():
    m={l.split(':')[0]:int(l.split()[1]) for l in open('/proc/meminfo')}
    used=m['MemTotal']-m['MemFree']-m['Buffers']-m['Cached']-m['SReclaimable']+m['Shmem']
    return [used//1024,m['MemTotal']//1024]
CORES=[]
def jiffies():
    return [[sum(v[:8]),v[3]+v[4]] for v in ([int(x) for x in l.split()[1:]] for l in open('/proc/stat') if re.match(r'cpu[0-9]',l))]
def watt():
    return round(num(B+'current_now')*num(B+'voltage_now')/1e12,2)
def live():
    old=jiffies()
    while True:
        time.sleep(10); new=jiffies()
        CORES[:]=[round(100*(1-(n[1]-o[1])/max(1,n[0]-o[0]))) for o,n in zip(old,new)]; old=new
        m=mem(); w=-watt() if not num(U+'online') and watt()<0 else None
        L.append([cputemp(),m[0]*100//m[1],round(sum(CORES)/max(1,len(CORES))),w])
def procs():
    out=[]
    for p in glob.glob('/proc/[0-9]*'):
        d=dict(l.split(':',1) for l in rd(p+'/status').splitlines() if ':' in l)
        if 'VmRSS' in d: out.append([d['Name'].strip(),int(d['VmRSS'].split()[0])//1024,p[6:]])
    return sorted(out,key=lambda x:-x[1])[:8]
def light(v=None):
    for d in glob.glob('/sys/class/backlight/*'):
        mx=num(d+'/max_brightness')
        if v is not None: open(d+'/brightness','w').write(str(max(1,min(mx,int(v)))))
        return [num(d+'/brightness'),mx]
    return [0,1]
def safe(p):
    r=os.path.realpath(os.path.join(ROOT,p.lstrip('/')))
    if r!=ROOT and not r.startswith(ROOT+'/'): raise ValueError('Izin verilmeyen yol')
    return r
def ls(p):
    with os.scandir(safe(p)) as it:
        v=[[e.name,e.is_dir(),e.stat(follow_symlinks=False).st_size] for e in it]
    return sorted(v,key=lambda x:(not x[1],x[0].lower()))
PAGE='''<!doctype html><meta charset=utf-8><meta name=viewport content="width=device-width,initial-scale=1"><title>Vince</title><style>
:root{--bg:#eef2f1;--card:#fff;--ink:#10251f;--mut:#667b74;--on:#12865f;--off:#d64545;--lim:#d98200;--ln:#dfe7e4;--soft:#f3f7f5;color-scheme:light}
@media(prefers-color-scheme:dark){:root{--bg:#0c1613;--card:#14231e;--ink:#e8f3ee;--mut:#8fa9a0;--on:#3ad29b;--off:#ff7468;--lim:#ffb23e;--ln:#253b33;--soft:#1a2c26;color-scheme:dark}}
*{box-sizing:border-box}html{overflow-y:scroll}body{font:15px/1.45 system-ui,sans-serif;background:var(--bg);color:var(--ink);margin:0 auto;max-width:62rem;padding:.8rem}
header{display:flex;justify-content:space-between;align-items:center}h1{font-size:1.4rem;margin:.2rem 0}h2{font-size:1.05rem;margin:0 0 .8rem}
#st{display:flex;flex-wrap:wrap;gap:.35rem;margin:.6rem 0}#ts{position:fixed;left:50%;bottom:1rem;transform:translateX(-50%);background:var(--ink);color:var(--bg);padding:.6rem 1rem;border-radius:12px;z-index:5;max-width:90%}
.port{display:inline-block;background:var(--soft);border:1px solid var(--on);color:var(--on);border-radius:8px;padding:.1rem .5rem;text-decoration:none;font-weight:700}
nav button:before{display:block;font-size:1.15rem}nav button[data-t="0"]:before{content:"🔋"}nav button[data-t="1"]:before{content:"📊"}nav button[data-t="2"]:before{content:"📁"}nav button[data-t="3"]:before{content:"📶"}nav button[data-t="4"]:before{content:"🐳"}
section{box-shadow:0 2px 10px #0000000f}h2{border-left:4px solid var(--on);padding-left:.5rem}
#st>span{background:var(--card);border:1px solid var(--ln);border-radius:99px;padding:.2rem .65rem;font-size:.82rem;white-space:nowrap}
nav{display:grid;grid-template-columns:repeat(5,minmax(0,1fr));gap:.25rem;background:var(--card);border-radius:14px;padding:.3rem;position:sticky;top:0;z-index:2;margin-bottom:.8rem}
nav button{border:0;padding:.55rem 0;font-size:.82rem;overflow:hidden;text-overflow:ellipsis}nav .sel{background:var(--on);color:var(--bg);font-weight:700}
.tab{display:none;gap:.8rem;grid-template-columns:repeat(auto-fit,minmax(min(100%,19rem),1fr));align-items:start}.tab.sel{display:grid}
section{background:var(--card);border-radius:16px;padding:1rem;min-width:0;overflow-wrap:anywhere}.wide{grid-column:1/-1}.m{color:var(--mut);font-size:.85rem}
button,input{font:inherit;color:inherit;background:var(--soft);border:1px solid var(--ln);border-radius:10px;padding:.5rem .8rem;min-height:2.5rem}button{cursor:pointer}input[type=number]{width:5rem}input[type=file]{max-width:100%}
.row{display:flex;flex-wrap:wrap;gap:.5rem;align-items:center}ul{list-style:none;padding:0;margin:0}li{padding:.55rem 0;border-bottom:1px solid var(--ln)}li:last-child{border:0}
meter,input[type=range],progress{width:100%}pre{white-space:pre-wrap;overflow:auto}
#ring{width:11rem;height:11rem;border-radius:50%;margin:auto;display:grid;place-items:center;position:relative}#ring:before{content:"";position:absolute;inset:13px;border-radius:50%;background:var(--card)}
#big{position:relative;font-size:2.8rem;font-weight:800}#v,#bi,#pw{text-align:center}#v{font-weight:700}
.dot{display:inline-block;width:.65rem;height:.65rem;border-radius:50%;background:var(--off);margin-right:.4rem}.dot.ok{background:var(--on)}
.tiles{display:grid;grid-template-columns:repeat(2,minmax(0,1fr));gap:.5rem}.tile{background:var(--soft);border-radius:12px;padding:.6rem .7rem}.tile b{display:block;font-size:1.15rem}.tile.full{grid-column:1/-1}
.cards{display:grid;gap:.7rem;grid-template-columns:repeat(auto-fit,minmax(min(100%,16rem),1fr))}.box{background:var(--soft);border-radius:12px;padding:.8rem;min-width:0}.val{font-size:1.7rem;font-weight:800;display:block}
.tri{display:grid;grid-template-columns:repeat(3,1fr);text-align:center;margin-top:.5rem}.tri b{display:block}
.core{display:grid;grid-template-columns:4.2rem minmax(0,1fr) auto;gap:.5rem;align-items:center;padding:.15rem 0}.core span:last-child{min-width:6.5rem;text-align:right;font-variant-numeric:tabular-nums;font-size:.85rem}
#sl li,#dk li,#fl li{display:flex;flex-wrap:wrap;gap:.4rem;align-items:center}#sl .n,#dk .n{flex:1 1 100%}#fl .n{flex:1 1 10rem;min-width:0;color:inherit;text-align:left;background:none;border:0;padding:0}
</style>
<header><h1>Vince</h1><button id=lg onclick="setLang()"></button></header>
<div id=st></div><div id=ts role=status hidden></div>
<nav><button data-t=0 data-en="Battery">Pil</button><button data-t=1 data-en="System">Sistem</button><button data-t=2 data-en="Files">Dosyalar</button><button data-t=3 data-en="Network">Bağlantılar</button><button data-t=4 data-en="Docker">Docker</button></nav>
<div class=tab>
<section><div id=ring><div id=big></div></div><p id=v></p><p id=bi class=m></p><p id=pw style="text-align:center;font-size:1.2rem"></p></section>
<section><h2 data-en="Charge limit">Şarj sınırı</h2><p><span data-en="Start charging at">Şu yüzdede aç</span> <input id=lo type=number></p><p><span data-en="Stop charging at">Şu yüzdede kes</span> <input id=hi type=number></p>
<div class=row><button data-en="Save limits" onclick="go({a:'limits',lo:lo.value,hi:hi.value})">Sınırları kaydet</button><button data-en="Fill to 100%" onclick="go({a:'dolu'})">%100 doldur</button><button id=ot hidden data-en="Cancel full charge" onclick="go({a:'oto'})">%100 doldurmayı iptal et</button></div></section>
<section class=wide><h2 data-en="Battery, last 24 hours">Son 24 saatte pil</h2><p id=sm class=m></p><svg id=hc viewBox="0 0 720 220" style="height:auto;touch-action:pan-y"></svg><p id=hv class=m></p><ul id=log></ul></section></div>
<div class=tab>
<section><h2 data-en="Memory and disk">Bellek ve disk</h2>RAM <span id=rt></span><meter id=rm></meter>Disk <span id=dt></span><meter id=dm></meter><div id=sys class=tiles></div></section>
<section><h2 data-en="Screen">Ekran</h2><button id=sc onclick="go({a:'screen'})"></button><p data-en="Brightness">Parlaklık</p><input id=br type=range min=1 onchange="go({a:'light',v:this.value})"></section>
<section class=wide><h2 data-en="Live, last hour">Canlı, son 1 saat</h2><div id=gr></div></section>
<section><h2 data-en="Top memory users">En çok RAM kullananlar</h2><ul id=pr></ul></section>
<section><h2 data-en="Services">Servisler</h2><ul id=sl></ul></section>
<section class=wide><h2 data-en="System log">Sistem günlüğü</h2><button data-en="Show" onclick="go({a:'klog'})">Göster</button><pre id=kl style="white-space:pre-wrap;max-height:20rem;overflow:auto"></pre></section>
<section class=wide><h2 data-en="Processor">İşlemci</h2><div class=row id=pf></div><p id=fq></p></section>
<section><h2 data-en="Phone alerts (ntfy)">Telefon bildirimleri (ntfy)</h2><p><span data-en="Subscribe to this topic in the ntfy app:">ntfy uygulamasında bu konuya abone ol:</span><br><b id=tp></b></p><button data-en="Send test" onclick="go({a:'ntfy'})">Deneme gönder</button></section>
<section><h2 data-en="Power">Güç</h2><div class=row><button data-en="Restart" onclick="power('reboot')">Yeniden başlat</button><button data-en="Shut down" onclick="power('poweroff')">Telefonu kapat</button></div></section></div>
<div class=tab><section class=wide><h2 id=cwd></h2><div class=row><button data-en="Up one folder" onclick="up()">Üst klasör</button><button data-en="New folder" onclick="md()">Yeni klasör</button><label><span data-en="Upload">Yükle</span> <input type=file id=fu multiple onchange="send(this)"></label><label><span data-en="Upload folder">Klasör yükle</span> <input type=file webkitdirectory onchange="send(this)"></label></div><p id=df class=m></p><div id=ub hidden><progress id=up max=1 style="width:100%"></progress><p id=ut></p><button data-en="Cancel" onclick="stop=true;xhr&&xhr.abort()">İptal</button></div><ul id=fl></ul></section></div>
<div class=tab><section><h2 data-en="Mobile data">Mobil veri</h2><div id=mi class=tiles></div><p class=row><button id=md></button><button id=mp></button><button data-en="Re-detect SIM" onclick="go({a:'sim'})">SIM'i yeniden tanıt</button></p><p class=row>APN <input id=apn style="width:10rem"><button data-en="Save" onclick="go({a:'apn',v:apn.value})">Kaydet</button></p><p class=m data-en="Data uses your SIM package. WiFi stays first.">Veri SIM paketinden harcanır. WiFi önceliklidir.</p></section><section><h2 data-en="WiFi networks">WiFi ağları</h2><ul id=wf></ul></section><section><h2>Bluetooth</h2><div class=row><button id=bt onclick="go({a:'bt',on:S.bt})"></button><button id=sn data-en="Scan devices" onclick="scan()">Cihazları tara</button></div><ul id=bl></ul></section></div>
<div class=tab><section class=wide><h2 data-en="Docker containers">Docker konteynerleri</h2><ul id=dk></ul><p><button data-en="Show CPU and RAM use" onclick="go({a:'stats'})">CPU ve RAM kullanımını göster</button></p><pre id=ds style="white-space:pre-wrap"></pre></section></div>
<script>
let S=null,first=1,cwd='',F=[],en=localStorage.getItem('lang')=='en';const $=i=>document.getElementById(i),all=q=>[...document.querySelectorAll(q)],t=(a,b)=>en?b:a
const e=s=>String(s).replace(/[&<>"']/g,c=>'&#'+c.charCodeAt(0)+';'),full=n=>cwd?cwd+'/'+n:n
function tab(i){all('.tab').forEach((x,n)=>x.classList.toggle('sel',n==i));all('nav button').forEach((x,n)=>x.classList.toggle('sel',n==i));location.hash=i;if(i==2)files()}
all('nav button').forEach(b=>b.onclick=()=>tab(+b.dataset.t))
function paint(){all('[data-en]').forEach(x=>{x.dataset.tr??=x.textContent;x.textContent=t(x.dataset.tr,x.dataset.en)});$('lg').textContent=t('English','Türkçe');document.documentElement.lang=t('tr','en')}
function setLang(){en=!en;localStorage.setItem('lang',en?'en':'tr');paint();draw();files()}
let working=false
function toast(m,keep){let x=$('ts');x.textContent=m;x.hidden=false;clearTimeout(x.tm);if(!keep)x.tm=setTimeout(()=>x.hidden=true,3500)}
async function go(d){if(working){toast(t('Önceki işlem sürüyor','Still working'));return}working=true;toast(t('İşlem yapılıyor, bekleyin…','Working, please wait…'),1)
try{let r=await fetch('/act',{method:'POST',headers:{'X-P':'1'},body:JSON.stringify(d)}),m=await r.text()
if(d.a=='stats'){$('ds').textContent=m;toast(t('Tamamlandı','Done'))}else if(d.a=='klog'){$('kl').textContent=m;toast(t('Tamamlandı','Done'))}else if(m=='Tamam')toast(t('Tamamlandı ✓','Done ✓'));else toast((en?'Failed: ':'')+m);first=1;await load()}catch(x){toast(t('Bağlantı kurulamadı','Connection failed'))}working=false}
function power(a){if(confirm(a=='reboot'?t('Yeniden başlatılsın mı?','Restart the phone?'):t('Kapatılsın mı? Uzaktan açamazsınız.','Shut down? You cannot turn it on remotely.')))go({a})}
async function load(){S=await(await fetch('/state')).json();draw()}
function draw(){if(!S)return;status();let lo=+S.conf.ALT,hi=+S.conf.UST,off=S.mode.includes('[inhibit')
$('big').textContent=S.pct+'%';$('ring').style.background=`conic-gradient(var(--on) ${S.pct}%,var(--ln) 0)`
$('v').textContent=!S.service?t('Şarj sınırı servisi çalışmıyor','Charge limit service is not running'):S.temp>=45?t('Batarya sıcak, şarj durduruldu','Battery hot, charging stopped'):S.usb&&!off&&S.ma<-50?t('Uyarı: adaptör yetmiyor, pil azalıyor. Başka adaptör veya kablo deneyin','Warning: adapter is too weak, battery is draining. Try another adapter or cable'):!S.usb?t('Adaptör takılı değil, telefon pilden çalışıyor','Not plugged in, running on battery'):S.ma>20?t(`Şarj oluyor, %${S.conf.MOD=='dolu'?100:hi} olunca duracak`,`Charging, stops at ${S.conf.MOD=='dolu'?100:hi}%`):off?t(`Adaptörde, pil korunuyor. %${lo} altına inince dolacak`,`Plugged in, battery protected. Charges again at ${lo}%`):t('Adaptör takılı, pil şu an dolmuyor','Plugged in, not charging right now')
$('bi').textContent=`${S.usb?t('Adaptör takılı','Adapter connected'):t('Adaptör yok','No adapter')}, ${off?t('takılınca şarj etmeyecek','charging blocked'):t('takılıyken şarj serbest','charging allowed')}. ${S.ma} mA, ${S.volt.toFixed(2)} V, ${S.temp} °C`
if(first){$('lo').value=lo;$('hi').value=hi;first=0}
hist(lo,hi);procui();mobui();$('log').innerHTML=S.log.slice().reverse().map(l=>{let m=l.match(/^([^ ]+) ([^ ]+) yuzde=([0-9]+) -> ([^ ]+)/);if(!m)return'';let k={auto:[1,t('Şarj izni açıldı','Charging allowed')],'inhibit-charge':[0,t('Şarj durduruldu','Charging stopped')],takildi:[1,t('Adaptör takıldı','Adapter plugged in')],cikarildi:[0,t('Adaptör çıkarıldı','Adapter removed')],zayif:[0,t('Adaptör takılı ama pil azalıyor','Plugged in but battery is draining')]}[m[4]];return k?`<li>${dot(k[0])}<b>${m[2]}</b> <span class=m>${m[1]}</span> ${k[1]}, ${t('pil','battery')} %${m[3]}`:''}).join('')
for(const[m,x,v,u]of[['rm','rt',S.ram,'MB'],['dm','dt',S.disk,'GB']]){$(m).max=v[1];$(m).value=v[0];$(x).textContent=`${v[0]} / ${v[1]} ${u}`}
$('sys').innerHTML=[[t('Boş disk','Free disk'),S.free+' GB'],[t('İşlemci yükü','CPU load'),S.load+' / 8'],[t('Açık kalma','Uptime'),t(`${Math.floor(S.up/1440)} gün ${Math.floor(S.up/60)%24} sa ${S.up%60} dk`,`${Math.floor(S.up/1440)} d ${Math.floor(S.up/60)%24} h ${S.up%60} min`)],['IP',e(String(S.ip).split('/')[0])]].map(([k,v],i)=>`<div class="tile${i>1?' full':''}"><span class=m>${k}</span><b>${v}</b></div>`).join('')
$('sc').textContent=S.screen?t('Ekranı kapat','Turn screen off'):t('Ekranı aç','Turn screen on');$('bt').textContent=S.bt?t('Bluetooth kapat','Turn Bluetooth off'):t('Bluetooth aç','Turn Bluetooth on')
$('br').max=S.light[1];if(document.activeElement!=$('br'))$('br').value=S.light[0]
$('pr').innerHTML=S.procs.map(p=>`<li>${e(p[0])} <span class=m>${p[1]} MB</span>`).join('')
$('gr').className='cards';$('gr').innerHTML=[[t('Pilden tüketim','Battery drain'),3,'W',2],[t('İşlemci sıcaklığı','CPU temperature'),0,'°C',60],[t('RAM kullanımı','RAM use'),1,'%',100],[t('İşlemci kullanımı','CPU use'),2,'%',100]].map(([n,i,u,mx])=>chart(n,S.live.map(r=>r[i]),u,mx,i==1?S.ram[1]:0)).join('')
$('tp').textContent=S.topic;$('ot').hidden=S.conf.MOD!='dolu'
$('pw').textContent=S.ma<-20?t(`Bataryadan ${(-S.w).toFixed(2)} W harcanıyor`,`Drawing ${(-S.w).toFixed(2)} W from battery`):S.ma>20?t(`Bataryaya ${S.w.toFixed(2)} W giriyor`,`Charging at ${S.w.toFixed(2)} W`):S.usb?t('Adaptörden besleniyor (watt ölçülemiyor)','Running on adapter (watts not measurable)'):t('Akım çok düşük','Current very low')
$('df').textContent=t(`Boş alan ${S.free} GB, toplam ${S.disk[1]} GB`,`${S.free} GB free of ${S.disk[1]} GB`)
$('sl').innerHTML=S.sv.map(([n,ok],i)=>`<li><span class=n>${dot(ok)}<b>${n=='sarj'?t('Şarj sınırı','Charge limit'):n}</b> <span class=m>${ok?t('çalışıyor','running'):t('durdu','stopped')}</span></span><button onclick="go({a:'svc',n:S.sv[${i}][0]})">${t('Yeniden başlat','Restart')}</button>`+(n=='docker'||n=='bluetooth'?`<button onclick="go({a:'svcstop',n:S.sv[${i}][0],on:S.sv[${i}][1]})">${ok?t('Durdur','Stop'):t('Başlat','Start')}</button>`:'')).join('')
W=S.wifi.slice().sort((a,b)=>(b[2]=='*')-(a[2]=='*')||a[0].localeCompare(b[0]));$('wf').innerHTML=W.map((w,i)=>`<li class=row><span style="flex:1">${dot(w[2]=='*')}${e(w[0])} <span class=m>${e(w[1])}%</span></span>${w[2]=='*'?'':`<button onclick="wc(${i})">${t('Bağlan','Connect')}</button>`}`).join('')
$('dk').innerHTML=S.docker.length?S.docker.map(c=>`<li><span class=n>${dot(c[1]=='running')}<b>${e(c[0])}</b> <span class=m>${c[1]=='running'?t('çalışıyor','running'):t('durdu','stopped')} · ${e(c[2])}</span></span><span class=n>${c[3].map(p=>`<a class=port target=_blank href="http://${location.hostname}:${p}">:${p}</a>`).join(' ')||'<span class=m>'+t('açık port yok','no open port')+'</span>'}</span>`+['start','stop','restart'].map((o,i)=>`<button onclick="go({a:'docker',op:'${o}',n:'${e(c[0])}'})">${t(['Başlat','Durdur','Yeniden başlat'][i],['Start','Stop','Restart'][i])}</button>`).join('')).join(''):'<li>'+t('Henüz konteyner yok','No containers yet')}
const dot=v=>`<span class="dot${v?' ok':''}"></span>`
async function scan(){$('sn').disabled=true;$('sn').textContent=t('Taranıyor, 8 sn','Scanning, 8 s');await go({a:'scan'});$('sn').disabled=false;$('sn').textContent=t('Cihazları tara','Scan devices')}
function status(){$('st').innerHTML=[[S.service,t('Şarj sınırı','Charge limit')],[S.usb,t('Adaptör','Adapter')],[S.usb&&S.ma>20,t('Şarj oluyor','Charging')],[S.ip.length,'WiFi'],[S.bt,'Bluetooth'],[S.mob.on,t('Mobil veri','Mobile data')],[S.screen,t('Ekran','Screen')]].map(([v,n])=>`<span>${dot(v)}${n}: ${v?t('açık','on'):t('kapalı','off')}</span>`).join('')
$('bl').innerHTML=S.btd.map(([m,n,p,c],i)=>`<li>${dot(c)}${e(n)} <span class=m>${c?t('bağlı','connected'):p?t('eşleşmiş','paired'):t('yeni','new')}</span> `+(c?[['disconnect',t('Bağlantıyı kes','Disconnect')]]:p?[['connect',t('Bağlan','Connect')],['remove',t('Unut','Forget')]]:[['pair',t('Eşleştir','Pair')]]).map(([o,l])=>`<button onclick="go({a:'btdev',op:'${o}',m:S.btd[${i}][0]})">${l}</button>`).join(' ')).join('')||'<li>'+t('Cihaz yok. Tara düğmesine basın.','No devices. Press scan.')}
async function files(){let r=await fetch('/ls?p='+encodeURIComponent(cwd));if(!r.ok)return;F=await r.json();$('cwd').textContent='/home/__USER__/'+cwd
$('fl').innerHTML=F.map((x,i)=>'<li>'+(x[1]?`<button class=n onclick="cwd=full(F[${i}][0]);files()">📁 ${e(x[0])}</button>`:`<a class=n href="/file?p=${encodeURIComponent(full(x[0]))}">📄 ${e(x[0])}</a><span class=m>${Math.ceil(x[2]/1024)} KB</span>`)+`<button onclick="ren(${i})">${t('Adlandır','Rename')}</button><button onclick="del(${i})">${t('Sil','Delete')}</button>`).join('')||'<li>'+t('Bu klasör boş','This folder is empty')}
function up(){cwd=cwd.split('/').slice(0,-1).join('/');files()}
async function md(){let n=prompt(t('Klasör adı','Folder name'));if(n){await go({a:'mkdir',p:full(n)});files()}}
async function del(i){if(confirm(F[i][0]+(F[i][1]?t(' klasörü ve İÇİNDEKİ HER ŞEY silinsin mi?',': delete folder and EVERYTHING in it?'):t(' silinsin mi?',': delete?')))){await go({a:'rm',p:full(F[i][0])});files()}}
let xhr=null,stop=false,busy=false
const mb=n=>(n/1048576).toFixed(1)
async function send(i){if(busy){alert(t('Önce süren yükleme bitsin','Wait for the current upload'));return}let v=[...i.files],base=cwd,total=v.reduce((a,f)=>a+f.size,0),done=0,bad=0,t0=Date.now();if(!v.length)return;busy=true;stop=false;$('ub').hidden=false
for(const[n,f]of v.entries()){if(stop)break;let name=f.webkitRelativePath||f.name,ok=await new Promise(res=>{xhr=new XMLHttpRequest();xhr.open('POST','/up?p='+encodeURIComponent(base?base+'/'+name:name));xhr.setRequestHeader('X-P','1')
xhr.upload.onprogress=ev=>{let now=done+Math.min(ev.loaded,f.size),sp=now/Math.max(.5,(Date.now()-t0)/1000),left=Math.round((total-now)/Math.max(1,sp));$('up').value=total?now/total:0;$('ut').textContent=`${n+1}/${v.length} ${f.name}. ${mb(now)} / ${mb(total)} MB, ${t('kalan','left')} ${mb(total-now)} MB, ${mb(sp)} MB/s, ${Math.floor(left/60)} ${t('dk','min')} ${left%60} ${t('sn','s')}`}
xhr.onload=()=>res(xhr.status==200);xhr.onerror=xhr.onabort=()=>res(false);xhr.send(f)});if(!ok)bad++;else done+=f.size}
busy=false;$('ub').hidden=true;i.value='';alert(stop?t('Yükleme iptal edildi','Upload cancelled'):t(`${v.length-bad} dosya yüklendi, ${bad} yüklenemedi`,`${v.length-bad} uploaded, ${bad} failed`));await load();files()}
async function ren(i){let n=prompt(t('Yeni ad','New name'),F[i][0]);if(n&&n!=F[i][0]){await go({a:'mv',p:full(F[i][0]),n});files()}}
let HP=[],T0=0,SPAN=3600
const hm=x=>new Date(x*1000).toLocaleTimeString('tr-TR',{hour:'2-digit',minute:'2-digit'})
function hist(lo,hi){let now=Date.now()/1000,a=S.hist.find(h=>h[0]>now-86400);T0=Math.min(now-3600,a?a[0]:now);SPAN=now-T0;let t0=T0,X=x=>34+(x-T0)/SPAN*680,Y=p=>10+(100-p)*1.8;HP=S.hist.filter(h=>h[0]>t0);let g=''
for(const p of[0,25,50,75,100])g+=`<path d="M34 ${Y(p)}H714" stroke="var(--ln)"/><text x=0 y=${Y(p)+4} font-size=11 fill="var(--mut)">${p}%</text>`
let step=[600,1800,3600,7200,14400].find(v=>SPAN/v<=7)||14400;for(let h=Math.ceil(t0/step)*step;h<now;h+=step)g+=`<text x=${X(h)} y=210 font-size=11 text-anchor=middle fill="var(--mut)">${hm(h)}</text>`
g+=`<path d="M34 ${Y(lo)}H714M34 ${Y(hi)}H714" stroke="var(--lim)" stroke-dasharray="5"/>`
HP.forEach(h=>{if(h[5])g+=`<rect x=${X(h[0])} y=190 width=1.2 height=6 fill="var(--on)"/>`})
let d='',last=0;for(const h of HP){d+=(h[0]-last>180?'M':'L')+X(h[0])+' '+Y(h[1]);last=h[0]}
$('hc').innerHTML=g+(HP.length?`<path d="M${X(HP[0][0])} 190L`+HP.map(h=>X(h[0])+' '+Y(h[1])).join('L')+`L${X(HP[HP.length-1][0])} 190Z" fill="var(--on)" opacity=.15 />`:'')+`<path d="${d}" fill=none stroke="var(--on)" stroke-width=2.5 />`
let use=HP.filter(h=>!h[6]&&h[3]<0).map(h=>-h[3]),avg=use.reduce((a,b)=>a+b,0)/(use.length||1)
$('sm').textContent=HP.length?t(`En düşük %${Math.min(...HP.map(h=>h[1]))}, en yüksek %${Math.max(...HP.map(h=>h[1]))}. Şarj olduğu süre ${HP.filter(h=>h[5]).length} dk, pilde geçen ${use.length} dk${use.length?', ortalama '+avg.toFixed(2)+' W':''}. Alttaki yeşil şerit şarj olduğu anlar.`,`Lowest ${Math.min(...HP.map(h=>h[1]))}%, highest ${Math.max(...HP.map(h=>h[1]))}%. Charging for ${HP.filter(h=>h[5]).length} min, on battery ${use.length} min${use.length?', average '+avg.toFixed(2)+' W':''}. The green strip marks charging.`):t('Kayıt yeni başladı.','Recording has just started.')}
$('hc').onpointermove=$('hc').onpointerdown=ev=>{let r=$('hc').getBoundingClientRect(),x=(ev.clientX-r.left)/r.width*720,at=T0+(x-34)/680*SPAN,h=HP.reduce((a,b)=>!a||Math.abs(b[0]-at)<Math.abs(a[0]-at)?b:a,null);if(h)$('hv').textContent=`${hm(h[0])}: %${h[1]}, ${h[2].toFixed(2)} V, ${h[3].toFixed(2)} W, ${h[4]} °C${h[5]?t(', şarj oluyor',', charging'):''}`}
function mobui(){let m=S.mob,off=m.state=='disabled'
$('mi').innerHTML=(m.found?[[t('Operatör','Operator'),m.op||'—'],[t('Sinyal','Signal'),m.sig?m.sig+'% '+m.tech.toUpperCase():'—'],[t('Durum','State'),off?t('modem kapalı','modem off'):m.on?t('veri açık','data on'):t('veri kapalı','data off')],[t('Bu oturum','This session'),m.mb+' MB']]:[[t('Modem','Modem'),t('bulunamadı','not found')]]).map(([k,v])=>`<div class=tile><span class=m>${k}</span><b>${e(v)}</b></div>`).join('')
$('md').textContent=m.on?t('Veriyi kapat','Turn data off'):t('Veriyi aç','Turn data on');$('md').onclick=()=>{if(m.on||confirm(t('Mobil veri paketinden harcanacak. Açılsın mı?','This uses your data package. Turn on?')))go({a:'data',on:!m.on})}
$('mp').textContent=off?t('Modemi aç','Turn modem on'):t('Modemi kapat','Turn modem off');$('mp').onclick=()=>go({a:'modem',on:off})
if(document.activeElement!=$('apn'))$('apn').value=m.apn}
let W=[]
function wc(i){let n=W[i][0],p=prompt(t(n+' parolası (kayıtlı ya da açık ağsa boş bırakın). Ağ değişince bu sayfa kopabilir; Tailscale adresinden girin.','Password for '+n+' (leave empty if saved or open). This page may disconnect; use the Tailscale address.'));if(p!==null)go({a:'wifi',n,p})}
function procui(){let c=S.freq
$('pf').innerHTML=c.ok?[['tasarruf','Tasarruf','Power saver'],['denge','Dengeli','Balanced'],['hiz','Performans','Performance']].map(([k,a,b])=>`<button style="${c.prof==k?'background:var(--on);color:var(--bg)':''}" onclick="go({a:'prof',n:'${k}'})">${t(a,b)}</button>`).join(''):''
$('fq').innerHTML=S.cores.map((u,i)=>`<div class=core><span>${t('Çekirdek','Core')} ${i+1}</span><meter max=100 value=${u}></meter><span><b>${u}%</b>${c.mhz[i]?' · '+c.mhz[i]+' MHz':''}</span></div>`).join('')+(c.ok?`<p class=m>${t('Frekans yöneticisi','Governor')}: ${e(c.gov)}, ${t('üst sınır','limit')} ${c.max} MHz</p>`:'')}
function chart(n,v,u,mx,mb){let x=v.filter(y=>y!=null),top=Math.max(mx,...x),f=y=>Math.round(y*100)/100,o=360-v.length,p=v.map((y,k)=>y==null?null:(o+k)+','+(95-y*88/top).toFixed(1)).filter(Boolean)
return `<div class=box><span class=m>${n}</span><span class=val>${x.length?f(x[x.length-1])+' '+u+(mb?' · '+Math.round(x[x.length-1]*mb/100)+' MB':''):'—'}</span><svg viewBox="0 0 360 100" preserveAspectRatio=none style="height:5rem"><path d="M0 7H360M0 51H360M0 95H360" stroke="var(--ln)" vector-effect=non-scaling-stroke />${p.length>1?`<polygon fill="var(--on)" opacity=.18 points="${p[0].split(',')[0]},95 ${p.join(' ')} ${p[p.length-1].split(',')[0]},95"/><polyline fill=none stroke="var(--on)" stroke-width=2 vector-effect=non-scaling-stroke points="${p.join(' ')}"/>`:''}</svg><div class="m" style="text-align:center">${t('Son 1 saat (sağ uç: şimdi)','Last hour (right edge: now)')}</div>${x.length?`<div class=tri>${[[t('En düşük','Low'),Math.min(...x)],[t('Ortalama','Average'),x.reduce((a,b)=>a+b,0)/x.length],[t('En yüksek','High'),Math.max(...x)]].map(([k,y])=>`<div><span class=m>${k}</span><b>${f(y)} ${u}</b>${mb?`<span class=m>${Math.round(y*mb/100)} MB</span>`:''}</div>`).join('')}</div>`:`<div class=m>${t('Yalnızca kablo çekiliyken ölçülür','Measured only when unplugged')}</div>`}</div>`}
paint();tab(+location.hash.slice(1)||0);load();setInterval(load,10000)
</script>'''
class R(BaseHTTPRequestHandler):
    def log_message(s,*a): pass
    def out(s,code,body,t='text/plain'):
        b=body.encode(); s.send_response(code)
        if code==401: s.send_header('WWW-Authenticate','Basic realm="Vince"')
        s.send_header('Content-Type',t+'; charset=utf-8'); s.send_header('Content-Length',str(len(b))); s.end_headers(); s.wfile.write(b)
    def ok(s):
        want='Basic '+base64.b64encode(('__USER__:'+PW).encode()).decode()
        if hmac.compare_digest(s.headers.get('Authorization','').encode(),want.encode()): return True
        time.sleep(1); s.out(401,'Parola gerekli')
    def do_GET(s):
        if not s.ok(): return
        u=urllib.parse.urlsplit(s.path); p=urllib.parse.parse_qs(u.query).get('p',[''])[0]
        if u.path in('/ls','/file'):
            try:
                if u.path=='/ls': return s.out(200,json.dumps(ls(p)),'application/json')
                with open(safe(p),'rb') as f:
                    s.send_response(200); s.send_header('Content-Type','application/octet-stream')
                    s.send_header('Content-Disposition',"attachment; filename*=UTF-8''"+urllib.parse.quote(os.path.basename(p)))
                    s.send_header('Content-Length',str(os.fstat(f.fileno()).st_size)); s.end_headers()
                    return shutil.copyfileobj(f,s.wfile)
            except Exception as x: return s.out(400,str(x))
        if s.path=='/state': s.out(200,json.dumps(state()),'application/json')
        else: s.out(200,PAGE,'text/html')
    def do_POST(s):
        if not s.ok(): return
        if s.headers.get('X-P')!='1': return s.out(403,'Reddedildi')
        if s.path.startswith('/up?'):
            try:
                p=safe(urllib.parse.parse_qs(urllib.parse.urlsplit(s.path).query)['p'][0])
                n=int(s.headers['Content-Length'])
                if n>shutil.disk_usage(ROOT).free-(1<<30): return s.out(400,'Yer yetersiz')
                new=[]; d=os.path.dirname(p)
                while not os.path.exists(d): new.append(d); d=os.path.dirname(d)
                for d in reversed(new): os.mkdir(d); os.chown(d,UID,GID)
                with open(p,'xb') as f:
                    while n>0:
                        c=s.rfile.read(min(n,65536))
                        if not c: break
                        f.write(c); n-=len(c)
                if n>0: os.remove(p); return s.out(400,'Yarim kaldi')
                os.chown(p,UID,GID); return s.out(200,'Yuklendi')
            except FileExistsError: return s.out(400,'Bu adda dosya var')
            except Exception as x: return s.out(400,str(x))
        try: s.out(200,act(json.loads(s.rfile.read(min(int(s.headers['Content-Length']),2000)))))
        except Exception as x: s.out(400,str(x))
try: screen(False)
except OSError: pass
if rd(PF):
    try: profile(rd(PF))
    except OSError: pass
threading.Thread(target=sample,daemon=True).start()
threading.Thread(target=live,daemon=True).start()
threading.Thread(target=alerts,daemon=True).start()
def keys(dev):
    with open(dev,'rb') as f:
        while True:
            _,_,t,c,v=struct.unpack('llHHi',f.read(struct.calcsize('llHHi')))
            if t==1 and c==116 and v==1: screen(not screen())
for d in glob.glob('/dev/input/event*'):
    threading.Thread(target=keys,args=(d,),daemon=True).start()
ThreadingHTTPServer(('0.0.0.0',8790),R).serve_forever()
EOF

cat > /etc/init.d/sarj <<'EOF'
#!/sbin/openrc-run
description="Sarj siniri"
supervisor=supervise-daemon
command=/usr/local/bin/sarj
stop_post() {
  echo auto > /sys/class/power_supply/qcom-smbchg-usb/charge_behaviour
}
EOF
chmod 755 /etc/init.d/sarj
rc-update add sarj default
cat > /etc/init.d/panel <<'EOF'
#!/sbin/openrc-run
description="Vince paneli"
supervisor=supervise-daemon
command=/usr/bin/python3
command_args=/usr/local/bin/panel.py
EOF
sed -i "s/__USER__/$U/g" /usr/local/bin/panel.py
chmod 755 /usr/local/bin/sarj /etc/init.d/panel
rc-update add panel default
rc-service sarj restart
rc-service panel restart
echo "ntfy konusu: $(cat /etc/vince.ntfy)"

# --- guvenlik duvari: yalnizca ev agi ve Tailscale ---
mkdir -p /etc/nftables.d
NET=$(ip -4 route show dev wlan0 scope link | awk '{print $1; exit}')
if [ -n "$NET" ]; then
  P="tcp dport 8790 "
  sor "Ev agindaki cihazlara TUM portlar acilsin mi (Docker servisleri icin kolaylik)?" && P=""
  printf 'table inet filter {\n chain input {\n  ip saddr %s %saccept comment "sunucu ev agi"\n  iifname "tailscale*" accept comment "tailscale"\n }\n}\n' "$NET" "$P" > /etc/nftables.d/63_sunucu.nft
  rc-service nftables restart || true
  command -v docker >/dev/null && rc-service docker restart || true
fi
# --- ekran klavyesi ---
if sor "Sanal klavye (virtual keyboard) ve dokunmatik kurulsun mu?"; then
  apk add fbkeyboard font-dejavu
  cat > /etc/local.d/dokunmatik.start <<'EOF'
#!/bin/sh
( sleep 45
  grep -q Synaptics /proc/bus/input/devices || echo 2-0020 > /sys/bus/i2c/drivers/rmi4_i2c/bind
  modprobe uinput; sleep 3
  pkill -x fbkeyboard
  exec fbkeyboard -f /usr/share/fonts/dejavu/DejaVuSans.ttf
) >/dev/null 2>&1 &
EOF
  chmod +x /etc/local.d/dokunmatik.start
fi
# --- overclock (yalnizca hiz sinifi 2) ---
BIN=$(dmesg | grep -o 'speed_bin=[0-9]*' | tail -n 1 | cut -d= -f2)
echo "Islemci hiz sinifi: ${BIN:-okunamadi}"
if [ "$BIN" = 2 ] && sor "DENEYSEL overclock (2.2 istenir, olculen ~2.1 GHz). Veri bozulmasi ve kilitlenme riski sizindir. Acilsin mi?"; then
  apk add dtc
  cat > /usr/local/bin/oc-uygula <<'EOF'
#!/bin/sh
F=/boot/msm8953-xiaomi-vince.dtb; O=/opp-table-cpu/opp-2208000
fdtget -p $F $O | grep -q turbo-mode && { echo "OC yerinde"; exit 0; }
P=$(fdtget -t x $F /opp-table-cpu/opp-2016000 required-opps) || exit 1
cp $F $F.orig && cp $F /tmp/y.dtb &&
fdtput -t x /tmp/y.dtb $O opp-supported-hw 84 &&
fdtput -t x /tmp/y.dtb $O required-opps $P &&
fdtput /tmp/y.dtb $O turbo-mode &&
cp /tmp/y.dtb $F && sync && echo "OC uygulandi, reboot gerekli"
EOF
  cat > /etc/local.d/boost.start <<'EOF'
#!/bin/sh
( sleep 60
  C=/sys/devices/system/cpu/cpufreq
  [ "$(cat /etc/vince.profile 2>/dev/null)" = tasarruf ] && exit 0
  echo 1 > $C/boost && echo 2208000 > $C/policy0/scaling_max_freq
) >/dev/null 2>&1 &
EOF
  chmod +x /usr/local/bin/oc-uygula /etc/local.d/boost.start
fi
# --- Docker varsa: ag gelince konteynerleri yeniden baslat ---
if command -v docker >/dev/null; then
  cat > /etc/local.d/docker-gec.start <<'EOF'
#!/bin/sh
( i=0
  until nslookup cloudflare.com >/dev/null 2>&1 || [ $i -ge 60 ]; do sleep 5; i=$((i+1)); done
  sleep 30
  docker restart $(docker ps -q)
) >/dev/null 2>&1 &
EOF
  chmod +x /etc/local.d/docker-gec.start
fi
rc-update add local default || true
# --- kerneli sabitle (guncelleme sarj yamasini ezmesin) ---
K=linux-postmarketos-qcom-msm8953
V=$(apk list -I $K 2>/dev/null | awk '{print $1; exit}' | sed "s/^$K-//")
[ -n "$V" ] && apk add "$K=$V"
[ -x /usr/local/bin/oc-uygula ] && /usr/local/bin/oc-uygula || true
echo "Hazir: http://$(ip -4 -o addr show wlan0 | awk '{split($4,a,"/"); print a[1]}'):8790  kullanici: $U"
echo "Simdi 'reboot' yazin."
