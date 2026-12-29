// manual_read.js – reads the REAPER User Guide on the user's own Mac with macOS's PDFKit (run by manual_fetch.sh and manual_lib.lua with
// osascript -l JavaScript). The guide belongs to its author, Geoffrey Francis: nothing of it is part of IYLAV, everything made here stays on this Mac.
//   text PDF TEXT CHAPTERS   -> every page's text and the list of chapters (level, page, title)
//   page PDF NUMBER PNG      -> one page as a picture
ObjC.import('Foundation'); ObjC.import('AppKit'); ObjC.import('Quartz');
function save(s, file) { if (!$(s).writeToFileAtomicallyEncodingError(file, true, $.NSUTF8StringEncoding, null)) throw new Error('cannot write ' + file); }
function run(argv) {
  var doc = $.PDFDocument.alloc.initWithURL($.NSURL.fileURLWithPath(argv[1]));
  if (!doc || doc.isNil()) throw new Error('cannot open the PDF');
  var n = Number(doc.pageCount);
  if (argv[0] === 'page') {
    var p = Math.min(n, Math.max(1, Number(argv[2]) || 1));
    var img = doc.pageAtIndex(p - 1).thumbnailOfSizeForBox($.NSMakeSize(1400, 2000), 1);
    var rep = $.NSBitmapImageRep.imageRepWithData(img.TIFFRepresentation);
    if (!rep.representationUsingTypeProperties(4, $.NSDictionary.dictionary).writeToFileAtomically(argv[3], true)) throw new Error('cannot write the picture');
    return 'page ' + p;
  }
  var parts = [], out = [];
  for (var i = 0; i < n; i++) parts.push('\f=== PAGE ' + (i + 1) + '\n' + (ObjC.unwrap(doc.pageAtIndex(i).string) || ''));
  function walk(node, level) {
    for (var k = 0, c = Number(node.numberOfChildren); k < c; k++) {
      var o = node.childAtIndex(k), pg = 0;
      try { pg = Number(doc.indexForPage(o.destination.page)) + 1; } catch (e) {}
      if (pg >= 1 && pg <= n) out.push(level + '\t' + pg + '\t' + String(ObjC.unwrap(o.label) || '').replace(/\s+/g, ' '));
      if (level < 4) walk(o, level + 1);
    }
  }
  var r = doc.outlineRoot; if (r && !r.isNil()) walk(r, 1);
  save(parts.join('\n'), argv[2]); save(out.join('\n'), argv[3]);
  return n + ' pages, ' + out.length + ' chapters';
}
