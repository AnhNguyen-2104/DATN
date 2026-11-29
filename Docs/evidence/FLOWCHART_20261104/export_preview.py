from pathlib import Path
import xml.etree.ElementTree as ET
import html, math, re, sys
base = Path(__file__).parent
src = base / 'DATN_CAM1_CAM2_SCARA_SYSTEM_EDITABLE.drawio'
root = ET.parse(src).getroot()
assert root.tag == 'mxfile', root.tag
pages = root.findall('diagram')
assert len(pages)==4, f'Expected 4 pages; found {len(pages)}'
svgroot = 'http://www.w3.org/2000/svg'
def esc(s): return html.escape(str(s), quote=True)
def st(s): return dict(z.split('=',1) for z in s.split(';') if '=' in z)
def clean(s):
    return re.sub(r'<[^>]*>', '', str(s).replace('<br>', '\\n').replace('<br/>','\\n')).replace('&nbsp;',' ')
def wrap_label(label,width):
    lines=[]
    for segment in clean(label).split('\\n'):
        words=segment.split(); current=''
        for word in words:
            if len(current+' '+word)>max(11, int(width/9.9)) and current:
                lines.append(current); current=word
            else: current=(current+' '+word).strip()
        lines.append(current)
    return lines
for idx,d in enumerate(pages,1):
    model = d.find('mxGraphModel')
    width = int(model.get('pageWidth')); height=int(model.get('pageHeight'))
    cells = model.findall('./root/mxCell')
    vertices={c.get('id'):c for c in cells if c.get('vertex')=='1'}
    edges=[c for c in cells if c.get('edge')=='1']
    assert len(vertices)>10 and len(edges)>5, (idx,len(vertices),len(edges))
    geom={id:{k:float(v) for k,v in c.find('mxGeometry').attrib.items() if k in ('x','y','width','height')} for id,c in vertices.items()}
    out=[]
    out.append(f'<svg xmlns="{svgroot}" width="{width}" height="{height}" viewBox="0 0 {width} {height}">')
    out.append('<defs><marker id="arr" markerWidth="9" markerHeight="7" refX="8" refY="3.5" orient="auto"><path d="M0 0 L8 3.5 L0 7 z" fill="#3276B6"/></marker><marker id="arrOrange" markerWidth="9" markerHeight="7" refX="8" refY="3.5" orient="auto"><path d="M0 0 L8 3.5 L0 7 z" fill="#C6883A"/></marker></defs>')
    out.append(f'<rect x="0" y="0" width="{width}" height="{height}" fill="#F8FBFF"/>')
    for id,c in vertices.items():
        if not (id.startswith('lane_') or id.startswith('banner_') or id.startswith('subtitle_')): continue
        g=geom[id]; s=st(c.get('style','')); color=s.get('fillColor','none')
        if id.startswith('subtitle_'):
            out.append(f'<text x="{g["x"]+4}" y="{g["y"]+20}" font-family="Arial" font-size="16" fill="#54708A">{esc(clean(c.get("value","")))}</text>')
        else:
            out.append(f'<rect x="{g["x"]}" y="{g["y"]}" width="{g["width"]}" height="{g["height"]}" rx="12" fill="{color}" stroke="#C8D8E7"/>')
            t=clean(c.get('value','')); inset=float(s.get('spacingLeft','18'))+5; out.append(f'<text x="{g["x"]+inset}" y="{g["y"]+38}" font-family="Arial" font-size="{28 if id.startswith("banner_") else 17}" font-weight="bold" fill="{"#FFFFFF" if id.startswith("banner_") else "#123565"}">{esc(t)}</text>')
    def attach(g,other):
        ax=g['x']+g['width']/2; ay=g['y']+g['height']/2
        bx=other['x']+other['width']/2;by=other['y']+other['height']/2
        if abs(bx-ax)>abs(by-ay)*1.25:
            return (g['x']+g['width'] if bx>ax else g['x'], ay)
        return (ax, g['y']+g['height'] if by>ay else g['y'])
    for edge in edges:
        a=geom.get(edge.get('source')); b=geom.get(edge.get('target'))
        if a is None or b is None: raise RuntimeError('Invalid edge reference '+edge.get('id'))
        x1,y1=attach(a,b); x2,y2=attach(b,a)
        pth=f'M{x1:.0f},{y1:.0f} '
        if abs(x2-x1)>abs(y2-y1)*1.25: pth+=f'L{(x1+x2)/2:.0f},{y1:.0f} L{(x1+x2)/2:.0f},{y2:.0f} L{x2:.0f},{y2:.0f}'
        else: pth+=f'L{x1:.0f},{(y1+y2)/2:.0f} L{x2:.0f},{(y1+y2)/2:.0f} L{x2:.0f},{y2:.0f}'
        orange='dashed=1' in edge.get('style','')
        color='#C6883A' if orange else '#3276B6'
        out.append(f'<path d="{pth}" fill="none" stroke="{color}" stroke-width="3" stroke-linejoin="round" {"stroke-dasharray=\"10 7\"" if orange else ""} marker-end="url(#{ "arrOrange" if orange else "arr"})"/>')
        lab=clean(edge.get('value',''))
        if lab:
            mx=(x1+x2)/2;my=(y1+y2)/2
            out.append(f'<rect x="{mx-60:.0f}" y="{my-16:.0f}" rx="4" width="120" height="24" fill="#FFFFFF" fill-opacity=".90"/><text x="{mx:.0f}" y="{my:.0f}" text-anchor="middle" font-size="13" font-weight="bold" font-family="Arial" fill="#375C78">{esc(lab)}</text>')
    for id,c in vertices.items():
        if id.startswith(('lane_','banner_','subtitle_','bg_')): continue
        g=geom[id]; s=st(c.get('style',''))
        fill=s.get('fillColor','#FFFFFF'); stroke=s.get('strokeColor','#A8BED1')
        x,y,w,h=(g.get(i,0) for i in ('x','y','width','height'))
        if id.startswith('txt_'):
            lines=wrap_label(c.get('value',''),w)
            for j,line in enumerate(lines):
                out.append(f'<text x="{x+2}" y="{y+22+j*22}" font-size="16" font-family="Arial" font-weight="bold" fill="{s.get("fontColor","#567")}">{esc(line)}</text>')
            continue
        if 'rhombus' in c.get('style',''):
            pts=f'{x+w/2:.0f},{y:.0f} {x+w:.0f},{y+h/2:.0f} {x+w/2:.0f},{y+h:.0f} {x:.0f},{y+h/2:.0f}'
            out.append(f'<polygon points="{pts}" fill="{fill}" stroke="{stroke}" stroke-width="2.2"/>')
        else:
            out.append(f'<rect x="{x}" y="{y}" width="{w}" height="{h}" rx="13" fill="{fill}" stroke="{stroke}" stroke-width="2.2" {"stroke-dasharray=\"8 6\"" if "dashed=1" in c.get("style","") else ""}/>')
        lines=wrap_label(c.get('value',''),w-24)
        fontsize=17 if len(lines)<=3 else 15.5
        lineheight=21; baseline=y+h/2 - (len(lines)-1)*lineheight/2+6
        for j,line in enumerate(lines):
            out.append(f'<text x="{x+w/2:.0f}" y="{baseline+j*lineheight:.0f}" text-anchor="middle" font-family="Arial" font-size="{fontsize}" font-weight="600" fill="#173657">{esc(line)}</text>')
    out.append('</svg>')
    output=base/f'DATN_PREVIEW_{idx:02d}.svg'; output.write_text('\\n'.join(out),encoding='utf-8')
    ET.parse(output)
    print(f'PASS page {idx} | {d.get("name")} | nodes={len(vertices)} edges={len(edges)} | SVG={output.name}')
print('PASS: EDITABLE DRAWIO XML AND 4 SVG PREVIEWS')
try:
    import cairosvg
    for idx in range(1,len(pages)+1):
        svg=base/f'DATN_PREVIEW_{idx:02d}.svg'
        cairosvg.svg2png(url=str(svg),write_to=str(base/f'DATN_PREVIEW_{idx:02d}.png'),output_width=1280)
    print('PASS png: cairosvg available')
except Exception as e: print('NO PNG renderer available: '+str(e))
