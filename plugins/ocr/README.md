# Text recognition

The launcher command *Text recognition* (also "Texterkennung", "OCR") runs
`fabric-ocr`: drag a region of the screen, and its text is read by
Tesseract and copied to the clipboard. English is always installed;
`tesseract-data-deu` adds German, and every installed language is used.
ZBar and libqrencode are installed for QR codes; no Fabric command uses
them yet.
