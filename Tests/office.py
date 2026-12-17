from docx import Document
from pptx import Presentation
from openpyxl import Workbook
d=Document(); d.add_heading('Word preview',0);d.add_paragraph('日本語の文書');d.save('Word.dat')
p=Presentation();s=p.slides.add_slide(p.slide_layouts[0]);s.shapes.title.text='PowerPoint preview';p.save('PowerPoint.dat')
w=Workbook();w.active.append(['Excel preview','合計']);w.active.append([100,200]);w.save('Excel.dat')
