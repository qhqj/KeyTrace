"""Rebuild the editable JSON presets with Python's standard library."""
import json
from pathlib import Path

OUT = Path(__file__).resolve().parents[1] / 'Resources/Layouts'
letters = dict(zip("ABCDEFGHIJKLMNOPQRSTUVWXYZ",[0,11,8,2,14,3,5,4,34,38,40,37,46,45,31,35,12,15,1,17,32,9,13,7,16,6]))
digits = dict(zip("1234567890",[18,19,20,21,23,22,26,28,25,29]))
functions = dict(zip(['F%d'%n for n in range(1,21)],[122,120,99,118,96,97,98,100,101,109,103,111,105,107,113,106,64,79,80,90]))
special = dict(zip("~-=[]\\;',./",[50,27,24,33,30,42,41,39,43,47,44]))
special.update(Esc=53,Tab=48,Caps=57,Back=51,Enter=36,Shift=56,RShift=60,Ctrl=59,RCtrl=62,
    Opt=58,ROpt=61,Cmd=55,RCmd=54,Space=49,Fn=63,Menu=110,Left=123,Up=126,Down=125,Right=124,
    Ins=114,Home=115,End=119,Del=117,PgUp=116,PgDn=121,Print=105,Scroll=107,Pause=113,
    Light=511,Lock=107,Clear=71,ISO=10,Yen=93,Ro=94,Eisu=102,Kana=104,Power=127)
num = dict(zip("n0 n1 n2 n3 n4 n5 n6 n7 n8 n9 n. n+ n- n* n/ nEnter".split(),[82,83,84,85,86,87,88,89,91,92,65,69,78,67,75,76]))
codes = {**letters,**digits,**special,**functions,**num}
labels = dict(Shift="⇧",RShift="⇧",Ctrl="⌃",RCtrl="⌃",Opt="⌥",ROpt="⌥",Cmd="⌘",RCmd="⌘",
    Enter="↩",Back="⌫",Left="←",Down="↓",Right="→",Up="↑",Tab="⇥",Caps="⇪",Space="space",
    Print="Prt",Light="☀",Lock="Lock",ISO="§",Yen="¥",Ro="_",Eisu="英数",Kana="かな",Power="⏻",
    nEnter="↵",Fn="fn",Scroll="Scr",Pause="Pau")
win = dict(Ctrl="Ctrl",RCtrl="Ctrl",Cmd="Win",RCmd="Win",Opt="Alt",ROpt="Alt",Shift="Shift",
    RShift="Shift",Enter="Enter",Caps="Caps",Back="Back",Tab="Tab",Clear="Num")
fingers = dict(zip("QWERTYUIOPASDFGHJKL;ZXCVBNM,./1234567890",[0,1,2,3,3,6,6,7,8,9]*4))
fingers.update(Space=4,Cmd=4,RCmd=5,Opt=3,ROpt=6,Left=6,Right=8,Up=7,Down=7)
for i, name in enumerate("n1 n2 n3 n4 n5 n6 n7 n8 n9".split()):
    fingers[name] = 6+i%3

def layout(idx,ident,name):
    keys=[]
    def row(y,items,x=0,h=1):
        if isinstance(items,str): items=items.split()
        for item in items:
            if isinstance(item,(int,float)):
                x+=item
                continue
            k,w,*height=item if isinstance(item,tuple) else (item,1)
            cap=dict(code=codes[k],label=labels.get(k,k[1:] if k in num else k),x=x,y=y,w=w,h=height[0] if height else h,
                     finger=fingers.get(k,0 if x<6 else 9))
            if k in win: cap['win']=win[k]
            if ident == 'air01':
                # Reserved 511 is outside the keyboard and media code ranges.
                if k=='Print': cap['label']='pts'
                if k=='Ins': cap['label']='ins'
                if k=='Light': cap.update(label='☼',firmware=True)
                if k=='~': cap['label']=chr(96)
                aliases={'F1':[259],'F2':[258],'F7':[274,276],'F8':[272],
                         'F9':[273,275],'F10':[263,74],'F11':[257,73],'F12':[256,72]}
                if k in aliases: cap['aliases']=aliases[k]
                if k in functions: cap['alternate']=[
                    'sun.min','sun.max','rectangle.3.group','magnifyingglass','mic','moon',
                    'backward.end.fill','playpause.fill','forward.end.fill',
                    'speaker.slash.fill','speaker.wave.1.fill','speaker.wave.3.fill'][int(k[1:])-1]
            keys.append(cap)
            x+=w
    apple=ident in ('magic','macbook','jis','iso')
    compact=ident in ('air01','compact','sixtyfive','ninety')
    small=ident in ('sixty','sixtyfive')
    extended=ident in ('full','extra','tkl')
    y=0 if small else 1 if compact else 0.82 if apple else 1.35
    fun=list(functions)[:12]
    if apple:
        row(0,[('Esc',1.5),*fun,('Power',1.5)],h=.72)
    elif compact and not small:
        row(0,['Esc',*fun,*(["Print","Ins","Light"] if ident=="air01" else ["Print","Scroll","Pause"])])
    elif extended:
        row(0,["Esc",1,*fun[:4],.5,*fun[4:8],.5,*fun[8:]])
        row(0,"Print Scroll Pause",15.3)
    row(y,[*"~1234567890-=",*(["Yen","Back"] if ident=="jis" else [("Back",2)])])
    row(y+1,[("Tab",1.5),*"QWERTYUIOP[]",*([.25,("Enter",1.25,2)] if ident in ('iso','jis') else [("\\",1.5)])])
    row(y+2,[("Caps",1.75),*"ASDFGHJKL;'",*(["\\"] if ident in ('iso','jis') else [("Enter",2.25)])])
    left=[("Shift",1.25),"ISO"] if ident=='iso' else [("Shift",2.25)]
    right=["Ro",("RShift",1.75)] if ident=='jis' else [("RShift",1.75),"Up"] if compact else [("RShift",2.75)]
    row(y+3,[*left,*"ZXCVBNM,./",*right])
    if apple:
        row(y+4,["Fn","Ctrl","Opt",("Cmd",1.25),*(["Eisu",("Space",3.5),"Kana"] if ident=='jis' else [("Space",5.5)]),("RCmd",1.25),"ROpt"])
        row(y+4.5,"Left Down Right",12,h=.5)
        row(y+4,"Up",13,h=.5)
        if ident=='magic':
            for k in keys[-4:-1:2]: k.update(y=y+4,h=1)
    elif compact:
        if ident=="air01":
            row(y+4,["Fn","Ctrl","Opt",("Cmd",1.25),("Space",6.25),("RCmd",1.25),("ROpt",1.25),"Left","Down","Right"])
        else:
            row(y+4,[("Ctrl",1.25),("Cmd",1.25),("Opt",1.25),("Space",6.25),"ROpt","Fn","RCtrl","Left","Down","Right"])
        if ident!='ninety':
            for n,key in enumerate(['Home','End','PgUp','PgDn'] if ident=='air01' else ['Del','Home','PgUp','PgDn']):
                row(y+n,[key],15)
    else:
        row(y+4,[(k,6.25 if k=="Space" else 1.25) for k in ["Ctrl","Cmd","Opt","Space","ROpt","RCmd","Menu","RCtrl"]])
    if extended:
        row(y,"Ins Home PgUp",15.3)
        row(y+1,"Del End PgDn",15.3)
        row(y+3,"Up",16.3)
        row(y+4,"Left Down Right",15.3)
    if ident in ("full","extra","ninety"):
        numx=15 if ident=='ninety' else 18.6
        if ident=='extra': row(0,"F16 F17 F18 F19",numx)
        if ident=='ninety': row(0,"Home End Del",16)
        row(y,"Clear n/ n* n-",numx)
        row(y+1,["n7","n8","n9",("n+",1,2)],numx)
        row(y+2,"n4 n5 n6",numx)
        row(y+3,["n1","n2","n3",("nEnter",1,2)],numx)
        row(y+4,["n0","n.","nEnter"][:2] if ident=="ninety" else [("n0",2),"n."],numx+(ident=="ninety"))
    assert len(set(k['code'] for k in keys))==len(keys),ident
    payload='{\n  "id": "'+ident+'", "name": "'+name+'",\n  "keys": [\n    '
    payload+=',\n    '.join(json.dumps(k,ensure_ascii=False) for k in keys)+'\n  ]\n}\n'
    (OUT/f'{idx:02}-{ident}.json').write_text(payload)
    print(name,len(keys))

for i, (ident, name) in enumerate([("air01","AKKO Air 01 · 84"),("magic","Apple Magic Keyboard"),
    ("macbook","MacBook"),("sixty","60% · 61"),("sixtyfive","65% · 68"),("compact","75% · 84"),
    ("tkl","TKL · 87"),("ninety","96%"),("full","ANSI · 104"),("extra","ANSI · 108"),
    ("iso","Apple ISO"),("jis","Apple JIS")]):
    layout(i,ident,name)
