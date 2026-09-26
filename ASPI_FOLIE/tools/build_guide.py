from pathlib import Path
import re
from xml.sax.saxutils import escape
from reportlab.platypus import SimpleDocTemplate, Paragraph, Spacer, Image, PageBreak, Preformatted, Table, TableStyle, KeepTogether
from reportlab.lib import colors
from reportlab.lib.styles import getSampleStyleSheet, ParagraphStyle
from reportlab.pdfbase import pdfmetrics
from reportlab.pdfbase.ttfonts import TTFont
from PIL import Image as PILImage

ROOT=Path(__file__).resolve().parents[1]
FONTS=ROOT/'tools'/'fonts'
for name,file in [('Body','DejaVuSans.ttf'),('Bold','DejaVuSans-Bold.ttf'),('Mono','DejaVuSansMono.ttf')]:pdfmetrics.registerFont(TTFont(name,str(FONTS/file)))
pdfmetrics.registerFontFamily('Body',normal='Body',bold='Bold',italic='Body',boldItalic='Bold')
styles=getSampleStyleSheet()
styles.add(ParagraphStyle(name='Text',fontName='Body',fontSize=10.2,leading=15,textColor=colors.HexColor('#24354C'),spaceAfter=9))
styles.add(ParagraphStyle(name='TitleBrand',fontName='Bold',fontSize=35,leading=40,textColor=colors.HexColor('#382469'),spaceAfter=12))
styles.add(ParagraphStyle(name='HeadingBrand',fontName='Bold',fontSize=22,leading=28,textColor=colors.HexColor('#382469'),spaceAfter=16))
styles.add(ParagraphStyle(name='Eyebrow',fontName='Bold',fontSize=10,leading=14,textColor=colors.HexColor('#704AE6'),spaceAfter=8))
styles.add(ParagraphStyle(name='SmallBrand',fontName='Body',fontSize=8.5,leading=12,textColor=colors.HexColor('#657287'),spaceAfter=7))
styles.add(ParagraphStyle(name='CodeBrand',fontName='Mono',fontSize=8.5,leading=12,backColor=colors.HexColor('#F1F3F8'),borderPadding=10,spaceBefore=6,spaceAfter=12))

def markup(text):
    text=escape(text)
    text=re.sub(r'\*\*(.*?)\*\*',r'<b>\1</b>',text)
    text=re.sub(r'`(.*?)`',r'<font name="Mono">\1</font>',text)
    return text

def photo(path,maxw=511,maxh=600):
    w,h=PILImage.open(path).size;f=min(maxw/w,maxh/h)
    return Image(str(path),width=w*f,height=h*f)

def footer(c,doc):
    c.saveState();w,h=doc.pagesize
    c.setFillColor(colors.HexColor('#704AE6'));c.rect(42,h-27,38,3,fill=1,stroke=0)
    c.setFont('Body',8);c.setFillColor(colors.HexColor('#657287'))
    c.drawString(42,24,'ASPI FOLIE  /  GUIDE DE LANCEMENT  /  25.09.2026')
    c.drawRightString(w-42,24,str(doc.page));c.restoreState()

story=[Paragraph('VERSION 4.0 - NOUVELLE DIRECTION ARTISTIQUE, HALL DES CHAMPIONS, AURAS',styles['Eyebrow']),Paragraph('ASPI FOLIE',styles['TitleBrand']),photo(ROOT/'art/ASPI_FOLIE_miniature_1920x1080.png',maxh=315),Spacer(1,22),Paragraph('Le jeu est livré. Voici comment le mettre en ligne.',styles['HeadingBrand']),Paragraph('Une maison de sept vraies pièces meublées (objets posés au sol, sans plaques), un hall des champions avec tableaux à avatars et statue d’or, des auras de joueur animées par châssis, 89 modèles restylés sans visages, un buste Meshy prêt à importer, plus tout le jeu de la 3.0 : sacs, packs 3D, marché, missions, duels, vol par souffle, tutoriel, sauvegardes et achats déterministes.',styles['Text']),Paragraph('<b>À faire sur ton compte :</b> publier une expérience de test, importer les sons, configurer les produits retenus, exécuter la recette puis choisir l’audience publique.',styles['Text']),Paragraph('Le code et la géométrie ont été contrôlés hors moteur. L’exécution Roblox Studio, les paiements réels et les performances sur téléphone restent à valider. Cette distinction est conservée dans tout le dossier.',styles['SmallBrand']),PageBreak(),Paragraph('TON PARCOURS',styles['Eyebrow']),Paragraph('De l’ouverture à la publication',styles['HeadingBrand'])]
rows=[['Ordre','Action','Résultat attendu'],['1','Ouvrir la place et jouer','Collecter, vendre, améliorer'],['2','Publier sur ton compte','Expérience privée de test'],['3','Importer les sept WAV','Audio autorisé dans le jeu'],['4','Configurer les produits choisis','Prix et livraisons vérifiés'],['5','Tester seul, à plusieurs et sur mobile','Recette sans anomalie bloquante'],['6','Ajouter icône et miniature','Page fidèle au contenu'],['7','Compléter les démarches Roblox','Audience autorisée'],['8','Publier et suivre les premiers joueurs','Mises à jour sans perdre les profils']]
t=Table([[Paragraph(escape(cell),styles['SmallBrand']) for cell in row] for row in rows],colWidths=[43,220,248],repeatRows=1)
t.setStyle(TableStyle([('BACKGROUND',(0,0),(-1,0),colors.HexColor('#EEE9FC')),('ROWBACKGROUNDS',(0,1),(-1,-1),[colors.white,colors.HexColor('#F7F8FB')]),('VALIGN',(0,0),(-1,-1),'TOP'),('TOPPADDING',(0,0),(-1,-1),10),('BOTTOMPADDING',(0,0),(-1,-1),8)]));story+=[t,Spacer(1,22),Paragraph('Aucun modèle à fabriquer ou importer pour démarrer : les modèles natifs sont déjà dans la place. Les fichiers GLB permettent de les retoucher dans un logiciel 3D si tu le souhaites.',styles['Text']),Paragraph('Ne configure pas tout d’un coup. Commence par un test gratuit, ajoute les sons, puis active quelques produits après validation du parcours d’achat.',styles['Text'])]
text=(ROOT/'docs/LANCEMENT.md').read_text();sections=re.split(r'^## ',text,flags=re.M)[1:]
for section in sections:
    lines=section.strip().splitlines();story += [PageBreak(),Paragraph('MISE EN LIGNE / MODE D’EMPLOI',styles['Eyebrow']),Paragraph(markup(lines[0]),styles['HeadingBrand'])]
    paragraph=[];code=[];in_code=False
    def flush():
        if paragraph:
            story.append(Paragraph(markup(' '.join(paragraph)),styles['Text']));paragraph.clear()
    for line in lines[1:]:
        if line.startswith('```'):
            if not in_code:flush();in_code=True;code=[]
            else:story.append(Preformatted('\n'.join(code),styles['CodeBrand']));in_code=False
        elif in_code:code.append(line)
        elif not line.strip():flush()
        elif line.startswith('- '):
            flush();story.append(Paragraph(markup(line[2:]),styles['Text'],bulletText='•'))
        elif line.startswith('> '):
            flush();story.append(Paragraph(markup(line[2:]),styles['Text']))
        else:paragraph.append(line)
    flush()
for title,name in [('Les aspirateurs et leurs modules','ASPI_FOLIE_equipement.png'),('Mado et les décors','ASPI_FOLIE_decor.png')]:
    story += [PageBreak(),Paragraph('GÉOMÉTRIE LIVRÉE',styles['Eyebrow']),Paragraph(title,styles['HeadingBrand']),photo(ROOT/'art'/name,maxh=610),Spacer(1,10),Paragraph('Rendu de la géométrie réelle du dossier. L’éclairage, l’interface et les performances en jeu se vérifient dans Roblox Studio. La collection complète est fournie dans les planches haute résolution de art/.',styles['SmallBrand'])]
SimpleDocTemplate(str(ROOT/'GUIDE_LANCEMENT.pdf'),pagesize=(595.28,841.89),rightMargin=42,leftMargin=42,topMargin=44,bottomMargin=44,title='ASPI FOLIE - Guide de lancement',author='ASPI FOLIE').build(story,onFirstPage=footer,onLaterPages=footer)
print('Created GUIDE_LANCEMENT.pdf')
