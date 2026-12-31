/// How many arrays and objects a request's JSON may have inside each other.
///
/// Encoding or validating a value takes stack space for each level, so
/// without a limit a small body could overflow the stack.
const int maxJsonNestingDepth = 512;

/// What the client is told about JSON that [isJsonNestedTooDeep].
const String jsonNestedTooDeepMessage =
    'JSON is nested deeper than $maxJsonNestingDepth levels.';

/// Whether [json], as UTF-8 bytes or code units, has more than
/// [maxJsonNestingDepth] arrays and objects inside each other.
///
/// It does not check that [json] is valid.
bool isJsonNestedTooDeep(List<int> json) {
  // Each level takes a character, so most bodies need no scan.
  if (json.length <= maxJsonNestingDepth) return false;
  var depth = 0;
  var inString = false;
  for (var index = 0; index < json.length; index++) {
    final unit = json[index];
    if (inString) {
      if (unit == 0x5c) {
        index++; // `\` escapes the next character, which can be a quote.
      } else if (unit == 0x22) {
        inString = false;
      }
      continue;
    }
    switch (unit) {
      case 0x22: // "
        inString = true;
      case 0x5b || 0x7b: // [ {
        if (++depth > maxJsonNestingDepth) return true;
      case 0x5d || 0x7d: // ] }
        depth--;
    }
  }
  return false;
}
