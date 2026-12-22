import numpy as np
from PIL import Image, ImageDraw, ImageFont, ImageFilter
import os
D=os.path.dirname(os.path.abspath(__file__))+'/wutongli7/'
KAI='/System/Library/AssetsV2/com_apple_MobileAsset_Font8/88d6cc32a907955efa1d014207889413890573be.asset/AssetData/Kaiti.ttc'
font=None
for i in range(12):
    try: f=ImageFont.truetype(KAI,300,index=i)
    except OSError: break
    print(i,f.getname())
    if f.getname()[0].endswith('SC') and f.getname()[1]=='Black': font=i
if font is None: font=0
im=Image.open(D+'../../assets/photos/wutongli7/exterior_blank.png').convert('RGB'); W,H=im.size
quad=[(418,325),(507,355),(485,420),(397,397)]
S=4; w,h=1200,900
flat=Image.new('L',(w,h),0); d=ImageDraw.Draw(flat)
for txt,size,cy in (('梧桐里',330,330),('7号',270,650)):
    d.text((w/2,cy),txt,font=ImageFont.truetype(KAI,size,index=font),fill=255,anchor='mm',stroke_width=5)
rng=np.random.default_rng(7)
def noise(n): return np.asarray(Image.fromarray((rng.random((n*3//4,n))*255).astype('uint8')).resize((w,h),Image.BICUBIC),float)/255
n=.5*noise(24)+.3*noise(80)+.2*noise(200)
a=np.asarray(flat,float)*np.clip(1.25-np.clip((n-.5)*3,0,1),.35,1)
flat=Image.fromarray(np.clip(a,0,255).astype('uint8'))
A=[];B=[]
for (x,y),(u,v) in zip(quad,[(0,0),(w,0),(w,h),(0,h)]):
    x*=S;y*=S
    A+=[[x,y,1,0,0,0,-u*x,-u*y],[0,0,0,x,y,1,-v*x,-v*y]];B+=[u,v]
c=np.linalg.solve(np.array(A,float),np.array(B,float))
m=flat.transform((W*S,H*S),Image.PERSPECTIVE,tuple(c),Image.BICUBIC).resize((W,H),Image.LANCZOS).filter(ImageFilter.GaussianBlur(.45))
m=np.asarray(m,float)[...,None]/255*.88
px=np.asarray(im,float); ink=np.array([48,34,30])/255
out=Image.fromarray(np.clip(px*(1-m)+px*ink*1.3*m,0,255).astype('uint8'))
out.save(D+'exterior_overlay_demo.png')
b=(350,290,550,450)
s=Image.new('RGB',(1640,640))
s.paste(Image.open(D+'exterior.png').convert('RGB').crop((350,310,510,438)).resize((800,640),Image.LANCZOS),(0,0))
s.paste(out.crop(b).resize((800,640),Image.LANCZOS),(840,0)); s.save('cmp.png')
