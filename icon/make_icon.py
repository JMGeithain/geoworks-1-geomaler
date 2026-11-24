# GeoMaler icon (own design): framed picture with sky, sun and hill, and a
# pencil across the corner. Formats as used by GeoWorks 1 app icons.
from PIL import Image
PAL=[(0,0,0),(0,0,170),(0,170,0),(0,170,170),(170,0,0),(170,0,170),(170,85,0),(170,170,170),
     (85,85,85),(85,85,255),(85,255,85),(85,255,255),(255,85,85),(255,85,255),(255,255,85),(255,255,255)]
T=-1
def pic(w,h,x0,y0,x1,y1,color,pencil=True,small=False):
    img=[[T]*w for _ in range(h)]
    def put(x,y,c):
        if 0<=x<w and 0<=y<h: img[y][x]=c
    iw,ih=x1-x0,y1-y0
    for y in range(y0,y1+1):
        for x in range(x0,x1+1):
            edge = x in (x0,x1) or y in (y0,y1)
            edge2 = not small and (x in (x0+1,x1-1) or y in (y0+1,y1-1))
            if edge: put(x,y,0)
            elif edge2: put(x,y,6 if color else 0)
            else:
                # sky / hill / sun inside
                b=2 if small else 2
                fx=(x-x0)/iw; fy=(y-y0)/ih
                hill = fy > 0.62 - 0.25*((fx-0.35)**2*-4+1)*0.6
                sun = ((fx-0.72)*iw)**2+((fy-0.32)*ih)**2 <= (ih*0.16)**2
                if color:
                    c = 2 if hill else (14 if sun else 11)
                else:
                    if hill: c = 0 if (x+y)%2==0 else 15
                    elif sun: c = 15
                    else: c = 15
                    # sun outline in mono
                    d=((fx-0.72)*iw)**2+((fy-0.32)*ih)**2
                    if not hill and abs(d**0.5-ih*0.16)<0.7: c=0
                put(x,y,c)
    if pencil:
        # pencil from lower left inside to outside lower right, 45 degrees
        L = (x1-x0)//2
        sx, sy = x1-L//2-2, y1-L//2-2
        for i in range(L):
            x=sx+i; y=sy+i - L//2
            for t in (-1,0,1):
                put(x+t, y-t, 0 if t!=0 and not color else (14 if color else 15) if t==0 else 0)
            if i==L-1: pass
        # tip
        tx, ty = sx-1, sy-L//2-1
        put(tx,ty,0); put(tx+1,ty,0); put(tx,ty+1,0)
    return img
icons={
 'c64x40':(64,40,True, dict(x0=12,y0=2,x1=51,y1=37,color=True)),
 'm64x40':(64,40,False,dict(x0=12,y0=2,x1=51,y1=37,color=False)),
 'c48x30':(48,30,True, dict(x0=9,y0=1,x1=38,y1=28,color=True)),
 'm48x30':(48,30,False,dict(x0=9,y0=1,x1=38,y1=28,color=False)),
 'm64x18':(64,18,False,dict(x0=20,y0=0,x1=43,y1=17,color=False,pencil=False,small=True)),
 'm48x14':(48,14,False,dict(x0=15,y0=0,x1=32,y1=13,color=False,pencil=False,small=True)),
}
out={}
for name,(w,h,color,p) in icons.items():
    out[name]=(w,h,color,pic(w,h,**p))
if __name__=='__main__':
    sheet=Image.new('RGB',(64*3*6+60,40*3),(0,128,128)); x=0
    for name,(w,h,color,img) in out.items():
        im=Image.new('RGB',(w,h),(0,170,170))
        for y in range(h):
            for xx in range(w):
                v=img[y][xx]
                if v!=T: im.putpixel((xx,y),PAL[v] if color else ((0,0,0) if v==0 else (255,255,255)))
        im=im.resize((w*3,h*3*(1 if h>20 else 2)),Image.NEAREST)
        sheet.paste(im,(x,0)); x+=im.width+6
    sheet.crop((0,0,x,120)).save('preview.png'); print('ok')
