enum HomeFilterChip { all, pdf, word, excel, ppt, txt, img, favorite }

class SupportedFormats {
  static const List<String> allFormatLabels = [
    'PDF', 'WORD', 'DOCX', 'DOC', 'EXCEL', 'PPT', 'EPUB', 'MOBI',
    'TXT', 'DJVU', 'CHM', 'RTF', 'ODT', 'FB2', 'AZW', 'COMIC',
    'CBR', 'CBZ', 'MD', 'IMG',
  ];

  static bool isImageExtension(String ext) {
    return ['jpg', 'jpeg', 'png', 'webp', 'bmp', 'gif']
        .contains(ext.toLowerCase());
  }

  static bool matchesFormatLabel(String ext, String label) {
    final e = ext.toLowerCase();
    switch (label) {
      case 'PDF':
        return e == 'pdf';
      case 'WORD':
        return e == 'doc' || e == 'docx';
      case 'DOCX':
        return e == 'docx';
      case 'DOC':
        return e == 'doc';
      case 'EXCEL':
        return e == 'xls' || e == 'xlsx';
      case 'PPT':
        return e == 'ppt' || e == 'pptx';
      case 'EPUB':
        return e == 'epub';
      case 'MOBI':
        return e == 'mobi';
      case 'TXT':
        return e == 'txt';
      case 'DJVU':
        return e == 'djvu' || e == 'djv';
      case 'CHM':
        return e == 'chm';
      case 'RTF':
        return e == 'rtf';
      case 'ODT':
        return e == 'odt';
      case 'FB2':
        return e == 'fb2';
      case 'AZW':
        return e == 'azw' || e == 'azw3';
      case 'COMIC':
        return e == 'cbr' || e == 'cbz';
      case 'CBR':
        return e == 'cbr';
      case 'CBZ':
        return e == 'cbz';
      case 'MD':
        return e == 'md';
      case 'IMG':
        return isImageExtension(e);
      default:
        return false;
    }
  }

  static HomeFilterChip? homeGroupForExtension(String ext) {
    final e = ext.toLowerCase();
    if (e == 'pdf') return HomeFilterChip.pdf;
    if (e == 'doc' || e == 'docx') return HomeFilterChip.word;
    if (e == 'xls' || e == 'xlsx') return HomeFilterChip.excel;
    if (e == 'ppt' || e == 'pptx') return HomeFilterChip.ppt;
    if (e == 'txt') return HomeFilterChip.txt;
    if (isImageExtension(e)) return HomeFilterChip.img;
    return null;
  }

  static bool isComplexOfflineFormat(String ext) {
    final e = ext.toLowerCase();
    return ['doc', 'docx', 'xls', 'xlsx', 'ppt', 'pptx', 'djvu', 'djv', 'chm', 'cbr']
        .contains(e);
  }
}
