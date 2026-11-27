import 'package:xml/xml.dart';

/// Premier descendant (ou soi-même) dont le nom local correspond, quel que soit le namespace.
XmlElement? findElement(XmlNode node, String localName) {
  if (node is XmlElement && node.localName == localName) return node;
  return node.descendantElements.where((e) => e.localName == localName).firstOrNull;
}

/// Texte du premier élément correspondant au chemin `a/b/c` (noms locaux).
///
/// Chaque segment cherche d'abord un enfant direct, puis un descendant :
/// tolérant aux enveloppes SOAP et aux variantes de schéma.
String? textAt(XmlNode node, String path) {
  XmlNode? cur = node;
  final segs = path.split('/');
  for (var i = 0; i < segs.length; i++) {
    final seg = segs[i];
    if (cur == null) return null;
    if (i == 0 && cur is XmlElement && cur.localName == seg) continue;
    cur = cur.childElements.where((e) => e.localName == seg).firstOrNull ?? findElement(cur, seg);
  }
  final t = cur?.innerText.trim();
  return t == null || t.isEmpty ? null : t;
}

/// Fixe le texte d'un enfant direct de [parent] ; le crée s'il manque.
void setChildText(XmlElement parent, String localName, String value) {
  final existing = parent.childElements.where((e) => e.localName == localName).firstOrNull;
  if (existing != null) {
    existing.innerText = value;
    return;
  }
  // Sans préfixe, l'élément hérite du namespace par défaut du parent.
  parent.children.add(XmlElement(XmlName(localName))..innerText = value);
}

/// Retourne l'enfant direct [localName] de [parent], en le créant si besoin.
XmlElement ensureChild(XmlElement parent, String localName) {
  final existing = parent.childElements.where((e) => e.localName == localName).firstOrNull;
  if (existing != null) return existing;
  final el = XmlElement(XmlName(localName));
  parent.children.add(el);
  return el;
}

void removeChild(XmlElement parent, String localName) {
  parent.children.removeWhere((n) => n is XmlElement && n.localName == localName);
}

String xmlEscape(String s) => s
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;')
    .replaceAll("'", '&apos;');
