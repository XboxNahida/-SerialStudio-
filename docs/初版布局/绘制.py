"""SerialStudio 初版布局图。运行本文件生成 PNG 与离线图册；不访问设备。"""
from pathlib import Path
from functools import lru_cache
from PIL import Image, ImageDraw, ImageFont, ImageChops, ImageOps
from html import escape
import json, math, os, subprocess
ROOT=Path(__file__).resolve().parent
OUT=ROOT/'页面'
OUT.mkdir(exist_ok=True)
S=2
catalog=[]
@lru_cache(None)
def font(n,style):
    return ImageFont.truetype('C:/Windows/Fonts/'+{'ui':'msyh.ttc','b':'msyhbd.ttc','m':'consola.ttf','mb':'consolab.ttf'}[style],round(n*S))
def mix(a,b,f):
    aa=tuple(bytes.fromhex(a[1:])); bb=tuple(bytes.fromhex(b[1:]))
    return '#'+''.join(f'{round(x+(y-x)*f):02x}' for x,y in zip(aa,bb))
icons={
 'wave':[[(1,14),(5,14),(8,5),(12,21),(16,8),(19,14),(23,14)]],
 'term':[[(3,5),(11,12),(3,19)],[(13,19),(22,19)]],
 'folder':[[(2,7),(9,7),(12,10),(22,10),(22,20),(2,20),(2,7)]],
 'clock':[[(12,3),(18,5),(21,10),(21,15),(18,20),(12,22),(6,20),(3,15),(3,9),(6,5),(12,3)],[(12,7),(12,13),(17,15)]],
 'arrow':[[(4,12),(20,12)],[(14,6),(20,12),(14,18)]],
 'link':[[(2,6),(9,6),(9,12),(2,12),(2,6)],[(15,12),(22,12),(22,18),(15,18),(15,12)],[(6,12),(6,16),(15,16)],[(9,9),(18,9),(18,12)]],
 'usb':[[(10,2),(14,2),(14,7),(10,7),(10,2)],[(8,7),(16,7),(16,13),(12,17),(8,13),(8,7)],[(12,17),(12,22)]],
 'file':[[(5,2),(14,2),(20,8),(20,22),(5,22),(5,2)],[(14,2),(14,8),(20,8)],[(8,13),(17,13)],[(8,17),(15,17)]],
 'shell':[[(2,5),(22,5),(22,19),(2,19),(2,5)],[(7,10),(10,12),(7,14)],[(13,15),(17,15)]],
 'board':[[(5,5),(19,5),(19,19),(5,19),(5,5)],[(8,1),(8,5)],[(15,1),(15,5)],[(8,19),(8,23)],[(15,19),(15,23)],[(1,9),(5,9)],[(19,9),(23,9)],[(1,15),(5,15)],[(19,15),(23,15)]],
 'globe':[[(12,2),(18,4),(22,10),(21,16),(17,21),(11,22),(5,19),(2,13),(3,7),(7,3),(12,2)],[(3,12),(21,12)],[(12,2),(8,9),(8,16),(12,22),(16,15),(16,9),(12,2)]],
 'grid':[[(3,3),(10,3),(10,10),(3,10),(3,3)],[(14,3),(21,3),(21,10),(14,10),(14,3)],[(3,14),(10,14),(10,21),(3,21),(3,14)],[(14,14),(21,14),(21,21),(14,21),(14,14)]],
 'search':[[(10,3),(15,5),(17,10),(15,15),(10,17),(5,15),(3,10),(5,5),(10,3)],[(15,15),(22,22)]],
 'settings':[[(3,7),(21,7)],[(3,17),(21,17)],[(8,3),(8,11)],[(16,13),(16,21)]],
 'code':[[(7,5),(2,12),(7,19)],[(17,5),(22,12),(17,19)],[(14,3),(10,21)]],
 'upload':[[(12,18),(12,3)],[(6,9),(12,3),(18,9)],[(3,17),(3,21),(21,21),(21,17)]],
 'book':[[(4,3),(19,3),(19,21),(4,21),(4,3)],[(8,3),(8,21)],[(10,8),(16,8)],[(10,12),(16,12)]],
 'lock':[[(5,10),(19,10),(19,21),(5,21),(5,10)],[(8,10),(8,7),(9,4),(15,4),(16,7),(16,10)]],
 'pin':[[(5,4),(19,4),(16,9),(17,13),(20,15),(4,15),(7,13),(8,9),(5,4)],[(12,15),(12,22)]],
 'back':[[(19,12),(5,12)],[(11,6),(5,12),(11,18)]],
}
class Page:
    def __init__(self,tag='',dark=False,size=(860,570)):
        self.dark=dark; self.w,self.h=size
        cols=(['#101A25','#152330','#1B2C3C','#304151','#E8EFF6','#A0B3C3','#66DEC4','#143E3B','#8EBAFF','#F3BD78','#C5ACFF','#FF9E97'] if dark else ['#F2F5F7','#FFFFFF','#EDF2F5','#D6E0E5','#1B3040','#536B79','#007564','#D9EFE9','#345FA6','#945813','#70549C','#A94645'])
        self.bg,self.panel,self.raised,self.edge,self.ink,self.muted,self.a,self.soft,self.blue,self.gold,self.violet,self.red=cols
        self.im=Image.new('RGB',(self.w*S,self.h*S),self.bg); self.d=ImageDraw.Draw(self.im)
        self.rect(0,0,self.w,48,self.panel);self.line(0,47,self.w,47,self.edge)
        self.box(19,12,23,23,self.a,6);self.icon('wave',22,15,17,'#102B2A' if dark else '#FFFFFF')
        self.t(49,24,'SerialStudio',16,self.ink,'b'); self.t(153,24,'/   '+(tag or '工作台'),12,self.muted)
        self.icon('grid',self.w-164,15,17,self.muted); self.t(self.w-140,24,'全部工具',12)
        self.line(self.w-76,14,self.w-76,34,self.edge);self.icon('settings',self.w-63,15,16,self.muted);self.t(self.w-41,24,'设置',12)
    def t(self,x,y,s,n=13,c=None,style='ui'):
        s=str(s).replace('⌄','▾')
        if '▾' in s:
            parts=s.split('▾')
            for i,part in enumerate(parts):
                self.t(x,y,part,n,c,style);x+=self.tw(part,n,style)
                if i<len(parts)-1:
                    self.line(x,y-2,x+3,y+1,c or self.ink);self.line(x+3,y+1,x+6,y-2,c or self.ink);x+=8
            return
        self.d.text((round(x*S),round(y*S)),s,font=font(n,style),fill=c or self.ink,anchor='lm')
    def tw(self,s,n=13,style='ui'): return self.d.textlength(s,font=font(n,style))/S
    def rect(self,x,y,w,h,c):self.d.rectangle((x*S,y*S,(x+w)*S,(y+h)*S),fill=c)
    def box(self,x,y,w,h,c=None,r=9,o=None):
        self.d.rounded_rectangle(tuple(round(i*S) for i in (x,y,x+w,y+h)),radius=r*S,fill=c or self.panel,outline=o,width=S)
    def line(self,x1,y1,x2,y2,c=None,k=1):self.d.line((x1*S,y1*S,x2*S,y2*S),fill=c or self.edge,width=k*S)
    def dot(self,x,y,c,r=3):self.d.ellipse(((x-r)*S,(y-r)*S,(x+r)*S,(y+r)*S),fill=c)
    def icon(self,name,x,y,z,c):
        for points in icons[name]:
            self.d.line([(round((x+i*z/24)*S),round((y+j*z/24)*S)) for i,j in points],fill=c,width=max(2,round(z/13*S)),joint='curve')
    def title(self,head,sub):
        self.t(24,83,head,25,self.ink,'b');self.t(25,114,sub,12,self.muted)
    def btn(self,x,y,s,primary=False,w=None,h=32):
        w=w or max(48,self.tw(s,12,'b' if primary else 'ui')+25)
        self.box(x,y,w,h,self.a if primary else self.panel,7,None if primary else self.edge)
        self.t(x+(w-self.tw(s,12,'b' if primary else 'ui'))/2,y+h/2,s,12,('#0D302A' if self.dark else '#FFFFFF') if primary else self.ink,'b' if primary else 'ui')
        return w
    def chip(self,x,y,s,accent=None):
        c=accent or self.a;w=self.tw(s,11)+20;self.box(x,y,w,23,mix(self.panel,c,.115),7);self.t(x+10,y+11,s,11,c);return w
    def card(self,x,y,w,h):self.box(x,y,w,h,self.panel,11,self.edge)
    def label(self,x,y,s):self.t(x,y,s,11,self.muted,'b')
    def field(self,x,y,w,lab,val,drop=False):
        self.label(x,y,lab);self.box(x,y+14,w,35,self.bg,6,self.edge);self.t(x+10,y+31,val,13)
        if drop:self.t(x+w-20,y+31,'⌄',14,self.muted)
    def foot(self,left,right=''):
        y=self.h-30;self.line(18,y,self.w-18,y,self.edge);self.t(22,y+15,left,11,self.muted)
        if right:self.t(self.w-22-self.tw(right,11),y+15,right,11,self.muted)
    def toolbar(self,x,y,txt,action=''):
        self.t(x,y,txt,15,self.ink,'b')
        if action:self.t(self.w-42-self.tw(action,12),y,action,12,self.a)
    def panelrow(self,x,y,w,left,right='',selected=False):
        if selected:self.box(x,y,w,34,self.soft,5)
        self.t(x+9,y+17,left,12,self.a if selected else self.ink,'b' if selected else 'ui')
        if right:self.t(x+w-9-self.tw(right,11),y+17,right,11,self.muted)
    def overlay(self):
        lay=Image.new('RGB',self.im.size,'#0A1825');self.im=Image.blend(self.im,lay,.35);self.d=ImageDraw.Draw(self.im)
    def drawer(self,title,sub,width=330):
        self.overlay();x=self.w-width;self.rect(x,48,width,self.h-48,self.panel);self.line(x,48,x,self.h,self.edge)
        self.t(x+20,82,title,19,self.ink,'b');self.t(self.w-36,82,'×',21,self.muted);self.t(x+20,110,sub,12,self.muted)
        self.line(x+18,130,self.w-18,130,self.edge);return x+20
    def save(self,name,group,desc):
        i=len(catalog)+1;fname=f'{i:02d}-{name}.png';self.im.save(OUT/fname,optimize=True)
        catalog.append(dict(name=name,group=group,desc=desc,file=fname,size=f'{self.w} × {self.h}',dark=self.dark))
def motif(p,x,y,w,h,c,kind):
    """卡片右端的低对比度矢量纹样，给文字保留完整区域。"""
    shade=mix(c,p.panel,.72)
    if kind=='wave':
        for j in range(3):
            pts=[(0,24),(14,24),(20,24),(24,12),(30,43),(37,3),(44,32),(50,19),(56,24),(83,24)]
            for a,b in zip(pts,pts[1:]):p.line(x+a[0],y+j*7+a[1],x+b[0],y+j*7+b[1],shade)
    elif kind=='term':
        for j in range(3):
            for a,b in [((0,0),(17,15)),((17,15),(0,30)),((25,32),(51,32))]:p.line(x+j*10+a[0],y+j*4+a[1],x+j*10+b[0],y+j*4+b[1],shade)
    elif kind=='folder':
        for j in range(3):p.icon('folder',x+j*7,y+j*3,55,shade)
    else:
        for j in range(3):p.icon('clock',x+j*6,y+j*2,49,shade)
def home(dark=True,size=(860,570)):
    p=Page('首页',dark,size);small=p.w<800
    p.t(26,83,'这次要做什么？',28,p.ink,'b');p.t(27,117,'选择一个工作区，或接着上次的进度。',13,p.muted)
    cards=[('wave','串口调试','STM32 调试板   /   COM7','115200 bps   ·   未连接',p.a),('term','打开终端','MP257   /   SSH','上次使用的远端终端',p.blue),('folder','浏览文件','设备文件   /   SFTP','最近目录   /var/log',p.gold),('clock','继续上次调试','串口调试   /   STM32 调试板','今天 14:32   ·   恢复配置',p.violet)]
    w=(p.w-64)//2;h=(p.h-211)//2
    for i,(ic,t,m,s,c) in enumerate(cards):
        x=24+(i%2)*(w+16);y=150+(i//2)*(h+13);fill=mix(p.panel,c,.10 if dark else .055)
        p.box(x,y,w,h,fill,13,mix(p.edge,c,.24));p.box(x+16,y+15,35,35,mix(fill,c,.17),9);p.icon(ic,x+23,y+22,21,c)
        p.icon('arrow',x+w-39,y+21,17,c);motif(p,x+w-104,y+h-78,85,60,c,ic)
        p.t(x+17,y+70,t,22,p.ink,'b');p.t(x+18,y+h-41,m,14,p.ink);p.t(x+18,y+h-17,s,11,c)
    p.foot('工作台首页','启动行为可在设置中更改');return p

def picker(tag,title,sub,entries,note):
    p=Page(tag);p.title(title,sub)
    for i,(ic,t,desc,cid) in enumerate(entries):
        c=getattr(p,cid); cols=3 if len(entries) in (3,5,6) else 2
        w=(812-(cols-1)*12)//cols;x=24+(i%cols)*(w+12);y=148+(i//cols)*150
        p.card(x,y,w,136);p.box(x+13,y+13,32,32,mix(p.panel,c,.12),8);p.icon(ic,x+19,y+19,20,c);p.icon('arrow',x+w-32,y+18,16,c)
        p.t(x+14,y+70,t,18,p.ink,'b');p.t(x+14,y+102,desc,12,p.muted)
    p.foot(note);return p

def serial(size=(860,570)):
    p=Page('串口调试',size=size);w,h=size;small=w<800
    p.t(23,72,'STM32 调试板',20,p.ink,'b');p.t(191,73,'/   UART1',12,p.muted,'m')
    p.chip(w-313,60,'新串口接入 · COM8',p.gold);p.chip(w-121,60,'COM7 已连接')
    p.card(18,94,w-36,42)
    p.btn(26,99,'COM7  ▾',w=83);p.btn(116,99,'115200 bps  ▾',w=117)
    p.t(248,115,'8N1',12,p.muted,'m');p.btn(w-323,99,'Codex · 关闭',w=98);p.btn(w-218,99,'高级 · 默认',w=94);p.btn(w-116,99,'断开串口',w=89)
    bottom=h-110;p.card(18,144,w-36,bottom-144)
    p.t(32,164,'接收记录',15,p.ink,'b');p.t(118,164,'跟随最新',11,p.a)
    for dx,s in [(379,'＋ 从这里开始看'),(266,'查找'),(214,'保存'),(156,'查看解析 →'),(60,'···')]:p.t(w-dx,164,s,12,p.a if '解析' in s else p.muted)
    p.line(30,181,w-30,181,p.edge)
    rows=[
        ('14:32:01.016','RX','Bootloader v1.4.0'),
        ('14:32:01.021','RX','clock: HSE 8 MHz, SYSCLK 168 MHz'),
        ('14:32:01.033','RX','uart1: 115200 8N1'),
        ('14:32:01.042','RX','i2c1: sensor online at 0x48'),
        ('14:32:01.097','RX','STM32 ready'),
        ('14:32:02.110','TX','AT+VER?'),
        ('14:32:02.125','RX','FW 1.6.2  /  OK'),
        ('14:32:02.310','TX','AT+STATUS?'),
        ('14:32:02.328','RX','state=idle, faults=0'),
        ('14:32:02.347','RX','supply=3.31 V'),
        ('14:32:02.369','RX','temp=25.00 C'),
        ('14:32:02.406','RX','sample_count=128'),
        ('14:32:02.421','RX','OK')]
    n=10 if small else 13
    for j,s in enumerate(['时间','方向','内容']):p.label([35,154,213][j],193,s)
    for i,(tm,dr,v) in enumerate(rows[-n:]):
        y=212+i*18.5
        if i%2==1:p.rect(24,y-9,w-48,18,mix(p.panel,p.raised,.47))
        p.t(35,y,tm,12,p.muted,'m');p.t(155,y,dr,12,p.a if dr=='RX' else p.blue,'mb');p.t(213,y,v,14,p.ink,'m')
        assert y+8<bottom, (h,i,y,bottom)
    sy=h-102;p.card(18,sy,w-36,68)
    p.t(32,sy+15,'发送',13,p.ink,'b');p.t(92,sy+15,'★ 读版本    读状态',11,p.a)
    p.t(w-320,sy+15,'UTF-8 文本  ▾     CRLF  ▾',11,p.muted);p.t(w-100,sy+15,'定时…',11,p.muted)
    p.box(30,sy+29,w-160,29,p.bg,6,p.edge);p.t(42,sy+44,'AT+VER?',14,p.ink,'m');p.btn(w-117,sy+28,'发送',True,89,31)
    p.foot('COM7 已打开  ·  最近接收 14:32:02','待发 9 字节，含 CR LF');return p
def serialdrawer(kind):
    p=serial()
    if kind=='advanced':
        x=p.drawer('高级串口配置','COM7  /  STM32 调试板')
        for y,l,v in [(156,'数据位','8 位'),(224,'停止位','1 位'),(292,'校验','无校验'),(360,'流控','无流控')]:p.field(x,y,288,l,v,True)
        p.t(x,439,'控制线',12,p.muted);p.btn(x,454,'DTR · 关闭');p.btn(x+114,454,'RTS · 关闭')
        p.t(x,508,'连接期间不可更改端口格式。',12,p.muted);p.btn(x,526,'完成',True,288)
    elif kind=='access':
        x=p.drawer('Codex 访问权限','仅作用于当前会话 · COM7')
        for i,(t,s) in enumerate([('关闭','只允许在 APP 内手动操作'),('仅读取','允许读取记录与等待新数据'),('允许收发','允许读取，并发送文本或 HEX')]):
            y=148+79*i;p.box(x,y,289,65,p.soft if i==0 else p.panel,8,p.a if i==0 else p.edge)
            p.t(x+14,y+20,t,14,p.ink,'b');p.t(x+14,y+44,s,12,p.muted);p.t(x+258,y+23,'●' if i==0 else '○',14,p.a)
        p.t(x,406,'串口归工作台持有，Codex 复用同一会话。',12,p.muted)
        p.t(x,433,'断开或换板后，访问权限重置为关闭。',12,p.muted);p.btn(x,510,'完成',True,289)
    else:
        x=p.drawer('从 C 字节数组填入','先检查转换结果，再放进发送框。')
        p.field(x,159,288,'粘贴的数组','{0xAA, 0x55, 0x01, 0x00}')
        p.label(x,257,'HEX 预览');p.box(x,278,288,68,p.soft,8);p.t(x+14,312,'AA 55 01 00',22,p.a,'mb')
        p.t(x,370,'共 4 字节   ·   不追加结束符',12,p.muted);p.t(x,408,'填入不会向设备发送数据。',12,p.muted)
        p.btn(x,501,'填入发送框',True,289)
    return p
def terminal(dark=False,ended=False):
    p=Page('终端',dark);p.title('MP257','SSH   /   root@mp257.local')
    p.btn(543,68,'常用指令');p.btn(643,68,'查找');p.btn(705,68,'重新打开' if ended else '中断');p.btn(788,68,'···',w=44)
    p.card(24,139,812,381);p.chip(38,151,'MP257 · SSH');p.t(159,163,'本机 · PowerShell',12,p.muted);p.t(315,163,'＋',17,p.muted)
    p.line(25,185,834,185,p.edge)
    lines=[('root@mp257:~# pwd',p.ink),('/root',p.ink),('root@mp257:~# ls -1',p.ink),('board-agent',p.blue),('logs',p.blue),('sensors.json',p.ink),('root@mp257:~# ',p.ink)]
    if ended:lines=lines[:-1]+[('Connection to mp257.local closed.',p.muted)]
    for i,(v,c) in enumerate(lines):p.t(47,216+30*i,v,16,c,'m')
    if not ended:p.box(48+p.tw(lines[-1][0],16,'m'),389,2,17,p.a,0)
    p.line(39,463,819,463,p.edge)
    p.dot(49,490,p.gold if ended else p.a);p.t(61,490,'会话已退出 · 输出只读，可查找和复制' if ended else '会话进行中',12,p.muted)
    p.t(656,490,'Ctrl+Shift+F  查找',12,p.muted)
    p.foot('本机 SSH 进程退出码：255' if ended else 'Qt 内置终端','Ctrl+Shift+C / V   复制与粘贴');return p
def commands():
    p=terminal();x=p.drawer('常用指令','目标：MP257 · SSH · Linux',346)
    p.field(x,149,306,'按用途搜索','磁盘空间')
    p.label(x,223,'我的常用');p.panelrow(x,239,306,'查看剩余空间','已固定',True)
    p.t(x,296,'在 MP257 上查询文件系统用量。',13);p.field(x,331,306,'查询路径','/')
    p.label(x,402,'将填入');p.box(x,415,306,34,p.bg,6,p.edge);p.t(x+12,432,'df -h /',15,p.ink,'m')
    p.t(x,470,'看 Avail（可用空间）和 Use%（已用比例）。',12,p.muted);p.btn(x,496,'填入终端 · 不回车',True,306)
    p.t(x,550,'打开完整指令库  →',12,p.a);return p
def modal(p,title,sub,rows,primary):
    p.overlay();x,y=180,142;p.box(x,y,500,270,p.panel,13,p.edge);p.t(x+24,y+34,title,20,p.ink,'b');p.t(x+24,y+67,sub,13,p.muted);p.box(x+24,y+91,452,82,p.bg,7,p.edge)
    for i,row in enumerate(rows):p.t(x+38,y+113+i*26,row,14,p.ink,'m')
    p.t(x+24,y+193,'含换行；粘贴后，终端可能立即处理前面的行。',12,p.gold)
    p.t(x+24,y+238,'□ 去掉末尾换行',12,p.muted)
    p.btn(x+238,y+222,'取消',w=73);p.btn(x+320,y+222,primary,True,156);return p

def files():
    p=Page('文件');p.title('设备文件','MP257   /   SFTP');p.btn(647,70,'切换来源');p.btn(751,70,'高级',w=80)
    p.btn(24,143,'←',w=36);p.btn(69,143,'↑',w=36);p.box(114,143,598,32,p.panel,6,p.edge);p.t(128,160,'MP257     /     var     /     log',14,p.ink,'m');p.btn(724,143,'打开目录',w=110)
    p.card(24,189,812,286);p.toolbar(42,212,'/var/log','上传文件…');p.line(38,235,820,235,p.edge)
    for j,z in enumerate(['名称','类型','大小']):p.label([47,557,731][j],251,z)
    for i,(n,t,s) in enumerate([('journal','文件夹','—'),('boot.log','文本日志','18.4 KB'),('board-agent.log','文本日志','64.0 KB'),('sensor.csv','CSV 数据','9.3 KB'),('system.log','文本日志','42.8 KB')]):
        y=270+i*36
        if i==1:p.box(36,y,787,33,p.soft,5)
        p.icon('folder' if not i else 'file',46,y+8,16,p.gold if not i else p.muted);p.t(75,y+17,n,13,p.ink,'m');p.t(557,y+17,t,12,p.muted);p.t(731,y+17,s,12,p.muted,'m')
    p.t(28,504,'已选 boot.log',13);p.btn(624,486,'下载…',w=81);p.btn(714,486,'只读预览',True,120)
    p.foot('设备端   ·   1 个目录，4 个文件','双击目录进入，双击日志预览');return p
def previewfile():
    p=Page('文件   /   只读预览');p.title('boot.log','设备端   /   MP257   /var/log/boot.log')
    p.btn(625,69,'返回目录');p.btn(731,69,'另存为…',w=103)
    p.card(24,143,812,371);p.chip(40,158,'只读');p.t(102,169,'前 18.4 KB / 共 18.4 KB',12,p.muted);p.t(569,169,'看开头    看末尾    查找',12,p.a)
    p.line(39,198,820,198,p.edge)
    for i,l in enumerate(['[    0.000] Booting Linux on physical CPU 0x0','[    0.014] Machine model: MP257 development board','[    0.163] clocksource: arch_sys_counter','[    0.306] mmc0: new high speed MMC card','[    0.857] EXT4-fs: mounted filesystem','[    1.260] Started board-agent.service','[    1.632] Reached target Multi-User System.']):
        p.t(41,224+i*33,str(i+1).rjust(2),12,p.muted,'m');p.t(82,224+i*33,l,13,p.ink,'m')
    p.foot('读取范围已标注   ·   不修改设备文件','返回后保留原目录和选中项');return p
def netudp():
    p=Page('全部工具   /   网络收发');p.title('收发 UDP','本地数据报   /   按包查看实际来源');p.btn(663,68,'切换方式');p.btn(759,68,'高级',w=72)
    p.card(24,141,812,85);p.field(40,161,211,'本机接收端口','8765');p.field(271,161,332,'发送目标','192.168.1.52 : 9000');p.btn(698,175,'关闭 UDP',w=120)
    p.card(24,239,812,192);p.toolbar(39,261,'收到的数据报','查看解析  →');p.line(39,280,820,280,p.edge)
    for i,(a,b,c) in enumerate([('时间','实际来源','载荷 · HEX'),('14:32:04.110','192.168.1.52:9000','AA 55 09 C4 0D 0A'),('14:32:04.151','192.168.1.67:9020','53 54 41 54'),('14:32:04.209','192.168.1.52:9000','AA 55 09 C5 0D 0A')]):
        y=299+i*33;p.t(42,y,a,12,p.muted,'ui' if i==0 else 'm');p.t(259,y,b,12,p.a if i else p.muted,'ui' if i==0 else 'm');p.t(533,y,c,12,p.ink,'ui' if i==0 else 'm')
    p.field(26,458,640,'发送内容 · HEX','01 03');p.btn(683,472,'发送数据报',True,150)
    p.foot('UDP 已绑定   ·   本机端口 8765','发送目标不限制其他来源的接收');return p
def parse(offline=False):
    p=Page('全部工具   /   离线试解' if offline else '串口调试   /   查看解析')
    p.title('离线试解' if offline else '查看解析','本地样本   /   temp-frame.bin' if offline else '来源：STM32 调试板   /   COM7   /   选中报文 #028')
    p.btn(666,68,'替换样本' if offline else '返回收发');p.btn(761,68,'高级',w=70)
    p.card(24,143,812,132);p.t(40,166,'原始报文',15,p.ink,'b');p.chip(146,155,'6 字节');p.t(617,166,'自定义帧头 / 帧尾',12,p.muted)
    for i,(b,col) in enumerate(zip(['AA','55','09','C4','0D','0A'],[p.blue,p.blue,p.a,p.a,p.violet,p.violet])):
        x=39+i*68;p.box(x,190,56,40,mix(p.panel,col,.12),6);p.t(x+13,212,b,21,col,'mb')
    p.t(470,208,'帧头   /   有效载荷   /   帧尾',13,p.muted);p.t(40,253,'字段映射从有效载荷第 0 字节开始。',12,p.muted)
    p.card(24,288,812,183);p.t(40,313,'字段解释',16,p.ink,'b');p.line(40,336,817,336,p.edge)
    p.label(42,357,'温度  /  temperature');p.t(40,404,'25.00',36,p.a,'mb');p.t(158,409,'°C',17,p.muted)
    p.t(325,365,'原始值',12,p.muted);p.t(420,365,'09 C4  →  2500',15,p.ink,'m')
    p.t(325,397,'读取规则',12,p.muted);p.t(420,397,'偏移 0  ·  u16  ·  大端',13)
    p.t(325,429,'换算',12,p.muted);p.t(420,429,'2500 × 0.01 = 25.00',14,p.ink,'m')
    p.t(27,502,'当前试解不会更改在线会话。' if offline else '试改规则可先预览，应用后才影响当前会话。',12,p.muted);p.btn(688,486,'编辑字段规则',w=146)
    p.foot('离线样本   ·   与实时规则隔离' if offline else '实时来源   ·   原始数据保持不变','试解完成');return p
def internet(mqtt=False):
    p=Page('全部工具   /   网络');p.title('MQTT 消息' if mqtt else 'HTTP 请求','消息订阅与发布' if mqtt else '向指定地址发送请求，检查响应。')
    p.btn(744,69,'高级',w=90)
    p.card(24,140,812,83)
    if mqtt:
        p.field(40,158,523,'服务地址','mqtt://192.168.1.52:1883');p.chip(582,173,'已连接');p.btn(709,172,'断开',w=109)
        p.card(24,235,812,89);p.chip(40,247,'订阅');p.t(105,260,'发布',12,p.muted);p.box(40,280,585,31,p.bg,5,p.edge);p.t(50,296,'sensor/temperature',14,p.ink,'m');p.btn(643,280,'退订此主题',w=175)
        p.card(24,337,812,175);p.t(40,360,'收到的消息',15,p.ink,'b')
        for i,v in enumerate(['25.00','25.01','25.03']):p.t(42,398+i*31,'14:32:0'+str(i+2),12,p.muted,'m');p.t(187,398+i*31,'sensor/temperature',13,p.a,'m');p.t(530,398+i*31,'{"value": '+v+'}',14,p.ink,'m')
        p.foot('已确认订阅 1 个主题','QoS 0')
    else:
        p.field(40,159,114,'方法','GET',True);p.field(173,159,473,'URL','http://mp257.local/status');p.btn(670,174,'发送请求',True,147)
        p.card(24,238,812,270);p.t(41,264,'响应',16,p.ink,'b');p.chip(100,252,'200 OK');p.t(204,265,'18 ms',12,p.muted,'m');p.line(40,289,820,289,p.edge)
        for i,l in enumerate(['{','  "device": "MP257",','  "service": "board-agent",','  "online": true','}']):p.t(46,315+i*33,l,15,p.a if ':' in l else p.ink,'m')
        p.foot('响应正文   ·   application/json','响应头  ›')
    return p
def settings():
    p=Page('设置');p.title('设置与偏好','选择启动方式、外观与工具管理。')
    p.card(24,142,186,374)
    for i,n in enumerate(['启动与导航','外观与显示','工具链','更新与指令库','代理与数据']):p.panelrow(33,153+i*46,168,n,'',i==0)
    p.card(224,142,612,374);p.t(245,174,'启动与导航',18,p.ink,'b');p.line(245,199,816,199,p.edge)
    p.t(245,227,'启动时打开上次调试',16,p.ink,'b');p.t(245,259,'关闭时显示四卡首页，由你选择这次要做什么。',13,p.muted)
    p.box(753,214,48,26,p.edge,13);p.dot(767,227,p.panel,10)
    p.line(245,292,816,292,p.edge);p.label(245,320,'上次使用');p.t(245,351,'串口调试   /   STM32 调试板',16);p.t(246,382,'COM7  ·  115200 bps',13,p.muted,'m')
    p.box(244,421,570,65,p.soft,8);p.t(258,443,'恢复页面、目标和已保存的草稿。',13,p.a);p.t(258,467,'不会自动连接设备、发送命令或传输文件。',12,p.muted)
    p.foot('偏好自动保存在本机','默认：启动到首页');return p
def board():
    p=Page('全部工具   /   板载外设');p.title('板载外设','当前串口桥接   /   STM32 调试板 · COM7')
    p.btn(702,70,'切换来源',w=133)
    p.card(24,141,812,123);p.t(41,165,'选择总线',15,p.ink,'b')
    for i,t in enumerate(['I²C','SPI','USB']):p.box(40+i*263,189,251,49,p.soft if not i else p.bg,7,p.a if not i else p.edge);p.t(56+i*263,213,t,17,p.a if not i else p.muted,'mb')
    p.card(24,278,812,173);p.field(40,302,190,'总线号','1');p.field(247,302,234,'7 位地址 · HEX','50');p.field(498,302,318,'读取长度 · 字节','2')
    p.field(40,377,500,'写入数据 · HEX','00 10');p.btn(606,390,'执行一次读写',True,210)
    p.t(26,491,'响应',14,p.ink,'b');p.t(109,491,'等待手动执行。',13,p.muted);p.foot('按既有桥接协议执行','目标需运行配套桥接程序');return p

def library():
    p=Page('终端   /   完整指令库');p.title('完整指令库','Linux 目标 Shell   /   当前会话 MP257 · SSH');p.btn(695,68,'返回终端',w=140)
    p.card(24,143,812,55);p.box(37,154,470,32,p.bg,6,p.edge);p.icon('search',48,163,15,p.muted);p.t(75,170,'磁盘空间',13);p.btn(521,154,'按用途  ⌄',w=108);p.btn(642,154,'我的收藏',w=90);p.btn(746,154,'管理…',w=76)
    p.card(24,211,236,305);p.t(40,237,'搜索结果',15,p.ink,'b');p.panelrow(34,263,216,'查看剩余空间','★',True)
    p.card(273,211,563,305);p.t(291,237,'查看剩余空间',18,p.ink,'b');p.chip(674,225,'目标 Shell')
    p.t(292,275,'列出指定路径所在文件系统的容量与可用空间。',13,p.muted)
    p.chip(291,299,'参数填空');p.t(381,311,'选项',12,p.muted);p.t(443,311,'高级示例',12,p.muted)
    p.field(291,350,515,'查询路径','/');p.t(294,425,'预览',12,p.muted);p.t(357,425,'df -h /',15,p.ink,'m')
    p.t(292,481,'关注 Avail 与 Use% 两列。',12,p.muted);p.btn(639,464,'填入终端 · 不回车',True,171)
    p.foot('独立离线指令库','目标变更时需重新选择会话');return p
def toolsdrawer():
    p=home();x=p.drawer('全部工具','辅助工具按任务打开，首页保留四个主入口。',350)
    y=146
    for section,items in [('网络',[('link','TCP / UDP 收发'),('globe','HTTP 请求'),('wave','MQTT 消息')]),('数据',[('code','打开本地样本')]),('开发板',[('board','板载外设')])]:
        p.label(x,y,section);y+=16
        for ic,v in items:
            p.icon(ic,x+6,y+11,19,p.a);p.t(x+41,y+21,v,14);p.icon('arrow',p.w-47,y+13,14,p.muted);y+=41
        p.line(x,y+4,p.w-20,y+4,p.edge);y+=25
    return p
def tcp(listen=False):
    p=Page('全部工具   /   网络收发');p.title('等待设备连接' if listen else '连接设备','TCP 服务端' if listen else 'TCP 客户端')
    p.btn(641,69,'切换方式');p.btn(748,69,'高级',w=83)
    p.card(24,143,812,89);p.field(40,164,389,'本机监听地址' if listen else '目标主机 / IP','192.168.1.10' if listen else 'mp257.local')
    p.field(449,164,182,'监听端口' if listen else '目标端口','8765')
    p.btn(656,178,'停止监听' if listen else '连接设备',not listen,162)
    p.card(24,247,812,253);p.toolbar(40,274,'收发记录','查看解析  →');p.line(39,298,820,298,p.edge)
    p.box(381,326,98,43,p.soft,11);p.icon('link',416,335,27,p.a)
    st='正在监听，等待设备接入' if listen else '尚未连接目标设备'
    p.t((860-p.tw(st,18,'b'))/2,397,st,18,p.ink,'b')
    sub='设备连接 192.168.1.10:8765 后，可在这里收发。' if listen else '核对主机与端口后，点击「连接设备」。'
    p.t((860-p.tw(sub,13))/2,431,sub,13,p.muted)
    p.foot('监听已就绪   ·   目前没有对端' if listen else '未连接   ·   不会自动发送');return p
def restore():
    p=Page('串口调试');p.title('STM32 调试板','已恢复上次调试的配置和草稿');p.chip(690,72,'上次端口离线',p.gold)
    p.card(24,143,812,89);p.field(40,163,205,'上次串口','COM7 · 离线',True);p.field(263,163,172,'波特率','115200',True);p.btn(671,177,'重新选择端口',True,145)
    p.card(24,248,812,149);p.t(41,277,'等待原设备',17,p.ink,'b');p.t(41,316,'未检测到 COM7。重新插入设备，或手动选择其他端口。',14)
    p.t(41,356,'本次未接收数据，也未恢复上次会话的发送权限。',12,p.muted)
    p.card(24,411,812,104);p.t(41,438,'上次的发送草稿',14,p.ink,'b');p.box(39,458,619,35,p.bg,6,p.edge);p.t(53,475,'AT+VER?',14,p.ink,'m')
    p.box(681,458,134,35,p.raised,6);p.t(720,475,'未连接',12,p.muted)
    p.foot('继续上次调试   /   原工作页','不会自动重连或重发');return p
def trend():
    p=Page('串口调试   /   查看解析');p.title('字段趋势','串口来源：COM7   /   近 12 个解析样本');p.btn(702,69,'返回报文',w=130)
    p.card(24,144,812,351);p.t(42,169,'温度',17,p.ink,'b');p.chip(105,158,'°C');p.t(623,170,'数值字段  /  temperature',12,p.muted)
    vals=[24.88,24.92,24.91,24.96,24.95,24.93,25.00,25.02,25.01,25.04,25.02,25.03]
    for j in range(4):
        y=231+j*58;p.line(113,y,807,y,p.edge);p.t(47,y,f'{25.06-j*.06:.2f}',12,p.muted,'m')
    pts=[(114+j*61,231+(25.06-v)/.06*58) for j,v in enumerate(vals)]
    for f,t in zip(pts,pts[1:]):p.line(*f,*t,p.a,2)
    for x,y in pts:p.dot(x,y,p.a,3)
    for j in [0,3,7,11]:p.t(pts[j][0]-5,439,str(j+1),11,p.muted,'m')
    p.t(733,461,'样本序号',11,p.muted);p.foot('仅显示最近样本，不代表完整归档','当前值   25.03 °C');return p
def main():
    g='主工作区';a='首次选择与关键状态';b='附属工具';c='设置与布局边界'
    def save(p,n,grp,desc):p.save(n,grp,desc)
    save(home(),'四卡首页',g,'首页仅四个任务；右上文字入口通往附属工具。示例为已有使用记录。')
    save(serial(),'串口工作区',g,'常规端口配置、接收标记和发送预览常显。图中为新增 COM8 的 4 秒气泡，不切换正在用的 COM7。')
    save(terminal(),'终端工作区·浅色',g,'两个会话才显示标签，当前内容为 MP257。')
    save(files(),'设备文件',g,'已选设备上的普通文件。上一级与后退分开，上传和只读预览动作就近呈现。')
    save(terminal(True),'终端工作区·深色',g,'同一终端现场的深蓝灰外观，与浅色共用排版和语义。')
    save(settings(),'启动与导航设置',c,'启动时打开上次调试默认关闭；上次使用的任务不被设置页覆盖。')
    save(picker('终端','打开哪种终端？','选好后只显示这种连接需要的参数。',[('shell','本机终端','在电脑上使用 PowerShell 或 CMD','a'),('globe','SSH 终端','用账户和主机地址登录目标','blue'),('usb','ADB Shell','进入已授权的 Android 设备','gold'),('term','串口 Shell','通过 UART 与设备 Shell 交互','violet')],'以后可在会话顶部切换方式。'),'终端方式初选',a,'首次打开终端；已有会话不重复提问。')
    save(picker('文件','从哪里浏览文件？','只展示所选来源对应的目录和认证入口。',[('folder','本机或 U 盘','本机磁盘和可移动卷','a'),('link','共享目录','Windows SMB 共享','blue'),('lock','SFTP','通过 SSH 访问设备文件','violet'),('term','ADB 设备','USB 或网络 ADB','gold'),('usb','MTP 设备','USB 便携设备','a')],'已保存的来源可以直接恢复。'),'文件来源初选',a,'五种文件来源均可达，不把五套参数并排展示。')
    save(serialdrawer('advanced'),'串口高级抽屉',a,'常规参数仍留在收发页，低频配置展开后才显示。')
    save(serialdrawer('access'),'串口会话授权',a,'Codex 使用同一会话；默认关闭，由用户选择仅读或允许收发。')
    save(serialdrawer('hex'),'C数组填入预览',a,'用户检查字节数后仅填入，不直接发送。')
    save(terminal(ended=True),'终端断线只读',a,'仍可选取和复制，重新打开会创建新的交互过程。')
    save(modal(terminal(),'粘贴前检查','目标：MP257 · SSH    /    2 行，含换行',['pwd','ls -1'],'按原文粘贴'),'多行粘贴确认',a,'确认目标与多行内容；取消不发送任何字符。')
    save(commands(),'常用指令面板',a,'内容以“在哪里执行、结果看哪里”为主，显式填入到已选会话。')
    save(library(),'完整离线指令库',a,'与轻量面板分开；维护、参数、收藏和高级示例保留。')
    save(previewfile(),'设备日志只读预览',a,'显示真实来源、读取范围；不因为预览而改写设备文件。')
    save(toolsdrawer(),'全部工具抽屉',b,'从原首页右上角打开，网络、数据与外设没有新增首页磁贴。')
    save(picker('全部工具   /   网络收发','这次怎么收发数据？','按用途选择，网线和 Wi-Fi 沿用相同的网络工具。',[('link','连接设备','作为 TCP 客户端填写目标地址','a'),('shell','等待设备连接','在本机地址和端口监听 TCP','blue'),('wave','收发 UDP','指定接收端口和发送目标','violet')],'已有方式可直接恢复；不自动监听或发送。'),'网络方式初选',b,'主动打开的附属网络工具，不需先进入串口页。')
    save(netudp(),'UDP 收发现场',b,'示例有两个实际来源，已绑定不等于对端已应答。')
    save(internet(),'HTTP 请求',b,'以 GET 为例，正文、请求头等按需展开。')
    save(internet(True),'MQTT 消息',b,'按订阅或发布组织表单，保留实际确认订阅和消息来源。')
    save(parse(),'实时字段解析',b,'直接从串口选中报文进入；09 C4 按大端读出 2500，比例 0.01。')
    save(parse(True),'本地样本试解',b,'读取本地样本，不连接设备、不覆盖当前会话的规则。')
    save(board(),'板载外设',b,'现有 I²C、SPI、USB 桥接入口收在工具抽屉内，手动执行。')
    save(home(False,(760,500)),'首页·最小窗口',c,'760×500 逻辑像素；四个主入口和设置均在首屏。')
    save(restore(),'继续上次调试·目标离线',a,'第四张卡直接回到原工作页；保留草稿，不自动换板或连接。')
    save(tcp(),'TCP 客户端',b,'只填写目标主机与端口，不再要求选有线或无线。')
    save(tcp(True),'TCP 服务端监听',b,'监听已启动但还没有设备接入，不能显示为通信已就绪。')
    save(trend(),'解析·字段趋势',b,'附属数值视图，以样本序号为横轴，按需查看。')
    save(serial((760,500)),'串口·最小窗口',c,'760×500 完整显示 10 行近期收发正文，不计算列头；发送和断开依然可达。')
    export_wrap(c)
    index()
def export_wrap(group):
    qt=os.environ.get('SERIALSTUDIO_QML','C:/Qt/6.11.1/mingw_64/bin/qml.exe')
    env=dict(os.environ,QT_QPA_PLATFORM='offscreen',QT_QUICK_BACKEND='software',QT_FORCE_STDERR_LOGGING='1',QT_QPA_FONTDIR='C:/Windows/Fonts')
    run=subprocess.run([qt,str(ROOT/'长文本排版.qml')],env=env,capture_output=True,timeout=30,check=True)
    data=(run.stderr+run.stdout).decode('utf-8','replace').split('WRAP_REPORT ',1)[1].splitlines()[0]
    report=json.loads(data)
    (ROOT/'长文本实测.json').write_text(json.dumps(report,indent=2),encoding='utf-8')
    for i,(name,desc) in enumerate([('串口长文本·默认窗口','默认 14 px，Qt 实排中文、长路径、连续 HEX 和设备原始换行。'),('串口长文本·最小窗口','与默认窗口相同的消息和字号。视觉折行不改原文；超过视口后纵向滚动。'),('串口长报文·大字详情','252 字节报文，以 504 个连续 HEX 字符显示；17 px 字号，使用完整正文宽度。')]):
        no=len(catalog)+1;filename=f'{no:02d}-{name}.png';size=report[i]['window']
        with Image.open(OUT/filename) as im:
            assert im.size==tuple(int(k)*2 for k in size.split('x'))
        catalog.append(dict(name=name,group=group,desc=desc,file=filename,size=size.replace('x',' × '),dark=False))
def index():
    import collections
    # 图库为纯静态页面，单图链接可离线打开，无网络依赖。
    groups=['主工作区','首次选择与关键状态','附属工具','设置与布局边界']
    cards=''
    for j,g in enumerate(groups):
        cards+=f'<section id="g{j}"><h2>{g}</h2><div class="grid">'
        for i,k in enumerate(catalog,1):
            if k['group']!=g:continue
            url='页面/'+escape(k['file'],quote=True)
            cards+=f'<article><a href="{url}"><img loading="lazy" src="{url}" alt="{escape(k["name"])}"></a><h3><small>{i:02d}</small> {escape(k["name"])}</h3><p>{escape(k["desc"])}</p><footer>{k["size"]} 逻辑像素 · {"深色" if k["dark"] else "浅色"}</footer></article>'
        cards+='</div></section>'
    heads=''.join(f'<a href="#g{i}">{g}</a>' for i,g in enumerate(groups))
    css='*{box-sizing:border-box}body{margin:0;background:#f1f5f6;color:#1b3040;font:15px "Microsoft YaHei",sans-serif}main{max-width:1450px;padding:38px 4vw;margin:auto}header{padding:30px;background:#152836;color:white;border-radius:18px}header small{color:#74dfc8;letter-spacing:.13em}h1{font-size:32px;margin:12px 0}nav{display:flex;gap:10px;flex-wrap:wrap;margin:20px 0}a{color:#006e60}nav a{background:white;border:1px solid #cddcde;text-decoration:none;padding:9px 14px;border-radius:8px}.grid{display:grid;grid-template-columns:repeat(auto-fit,minmax(min(360px,100%),1fr));gap:18px}article{background:white;border-radius:13px;border:1px solid #d6e0e5;overflow:hidden}img{width:100%;display:block;border-bottom:1px solid #dee6e9}h2{margin-top:36px}h3,p,footer{margin:12px 15px}h3 small{color:#007564}p,footer{color:#536b79;line-height:1.6}header p{margin-left:0;color:#c4d6df}footer{font-size:12px}'
    doc=f'<!doctype html><html lang="zh-CN"><meta charset="utf-8"><meta name="viewport" content="width=device-width"><title>SerialStudio 初版布局图册</title><style>{css}</style><main><header><small>SERIALSTUDIO   /   DESIGN REVIEW   01</small><h1>初版布局图册</h1><p>{len(catalog)} 张成品布局稿 · 设备、时间和报文均为示例。点击图片查看原尺寸；不是 APP 运行截图。</p></header><nav>{heads}</nav>{cards}</main></html>'
    (ROOT/'图册.html').write_text(doc,encoding='utf-8')
    for n in range(0,len(catalog),8):
        group=catalog[n:n+8];board=Image.new('RGB',(1000,60+((len(group)+1)//2)*350),'#E8EEF0');d=ImageDraw.Draw(board)
        d.text((17,12),f'SerialStudio   /   初版布局     {n+1:02d}–{n+len(group):02d}',font=font(12,'b'),fill='#233E49')
        for j,k in enumerate(group):
            with Image.open(OUT/k['file']) as im: thumb=ImageOps.contain(im,(475,309),Image.Resampling.LANCZOS)
            x=17+j%2*493;y=55+(j//2)*350;board.paste(thumb,(x,y));d.text((x,y+313),f'{n+j+1:02d}   {k["name"]}',font=font(8,'ui'),fill='#233E49')
        board.save(ROOT/f'总览-{n//8+1}.jpg',quality=88)
    print('EXPORTED',len(catalog),'pages')
if __name__=='__main__':main()

# 后续页面
