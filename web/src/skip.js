function skipSvg(pose) {
  /* Skip's guide art of record (variant B composition, finished as vector
     14 Oct 2026): full ferry, the calendar smaller inside him as his
     cabin, board palette. Poses are prop/transform changes on one master. */
  var ink = "#21392E", hull = "#5B6BD5", cream = "#FAF4E4", flagGreen = "#2F7D4F", dotGreen = "#35704E", apricot = "#F0A868", wave = "#AEB8EC";
  var flagRot = pose === "point" ? "14" : pose === "goodbye" ? "-12" : "0";
  var flag = '<g transform="rotate(' + flagRot + ' 120 30)"><line x1="120" y1="8" x2="120" y2="48" stroke="' + ink + '" stroke-width="6.5" stroke-linecap="round"/><path d="M120 10 L149 19.5 L120 29 Z" fill="' + flagGreen + '"/></g>';
  var spray = pose === "celebrate" ? '<path d="M27 103 q-9 -9 -17 -7 M29 115 q-10 -3 -15 3" fill="none" stroke="' + apricot + '" stroke-width="5" stroke-linecap="round"/>' : "";
  var trail = pose === "goodbye" ? '<path d="M2 172 q8 -8 16 0 q8 8 16 0" fill="none" stroke="' + wave + '" stroke-width="5" stroke-linecap="round" opacity="0.55"/>' : "";
  var tilt = pose === "celebrate" ? ' transform="rotate(2 120 110)"' : pose === "point" ? ' transform="rotate(-2 120 110)"' : "";
  return '<svg viewBox="0 0 240 196" class="skip-svg" aria-hidden="true"><g' + tilt + '>' + spray +
    '<path d="M22 118 H218 L186 164 H54 Z" fill="' + hull + '" stroke="' + ink + '" stroke-width="7" stroke-linejoin="round"/>' +
    '<rect x="80" y="46" width="80" height="78" rx="13" fill="' + cream + '" stroke="' + ink + '" stroke-width="7"/>' +
    '<circle cx="98" cy="40" r="8" fill="none" stroke="' + ink + '" stroke-width="6"/>' +
    '<circle cx="142" cy="40" r="8" fill="none" stroke="' + ink + '" stroke-width="6"/>' +
    '<circle cx="102" cy="64" r="4.5" fill="' + dotGreen + '"/><circle cx="120" cy="64" r="4.5" fill="' + dotGreen + '"/><circle cx="138" cy="64" r="4.5" fill="' + apricot + '"/>' +
    '<circle cx="108" cy="88" r="6.8" fill="' + ink + '"/><circle cx="132" cy="88" r="6.8" fill="' + ink + '"/>' +
    '<circle cx="105.8" cy="85.8" r="2.1" fill="#fff"/><circle cx="129.8" cy="85.8" r="2.1" fill="#fff"/>' +
    '<circle cx="93" cy="98" r="4.6" fill="' + apricot + '" opacity="0.55"/><circle cx="147" cy="98" r="4.6" fill="' + apricot + '" opacity="0.55"/>' +
    '<path d="M108 99 q12 10 24 0" fill="none" stroke="' + ink + '" stroke-width="5" stroke-linecap="round"/>' + flag + '</g>' + trail +
    '<path d="M16 182 q16 -12 32 0 t32 0 t32 0 t32 0 t32 0 t32 0" fill="none" stroke="' + wave + '" stroke-width="8" stroke-linecap="round"/></svg>';
}
