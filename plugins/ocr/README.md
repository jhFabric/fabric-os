# Text and codes

The plugin adds three capture modes to the screenshot picker: press PRINT,
then Tab (Shift+Tab back) switches from *Screenshot* to *Text*, *QR code*
and *Barcode*; the bar at the bottom of the screen shows the mode. Drag a
region or click a window as for a screenshot, and `fabric-ocr` reads it:

- **Text:** Tesseract; English is always installed, `tesseract-data-deu`
  adds German, and every installed language is used.
- **QR code** and **Barcode** (EAN, UPC, Code 128, Code 39 and the other
  linear codes ZBar knows): several codes in the region give one line each.

The result is copied to the clipboard and shown in a notification; a web
address gets an *Open* button. The launcher commands *Text recognition*
("Texterkennung", "OCR"), *Read QR code* ("QR-Code lesen") and *Read
barcode* ("Barcode lesen") open the picker in that mode. Without the
plugin, PRINT takes screenshots only.
