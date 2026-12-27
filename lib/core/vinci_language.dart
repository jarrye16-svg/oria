import 'quick_entry.dart';

enum VinciCommand { cancel, resume, back, undo, change, transfer, other }

VinciCommand vinciCommand(String phrase) {
  final text = normalizeCardOwner(phrase);
  if (RegExp(r'^(?:cancel\w*|deixa pra la)\b').hasMatch(text)) {
    return VinciCommand.cancel;
  }
  if (RegExp(r'^(?:retom\w*|continuar rascunho)\b').hasMatch(text)) {
    return VinciCommand.resume;
  }
  if (RegExp(r'^(?:volt\w*|passo anterior)\b').hasMatch(text)) {
    return VinciCommand.back;
  }
  if (RegExp(r'^(?:desfaz|desfazer|desfaca)\b').hasMatch(text)) {
    return VinciCommand.undo;
  }
  if (RegExp(r'^(?:nao[, ]+foi|na verdade|troc\w*|mud\w*)\b').hasMatch(text))
    return VinciCommand.change;
  if (RegExp(r'^transferi\b').hasMatch(text)) return VinciCommand.transfer;
  return VinciCommand.other;
}

String? vinciNearMatch(String phrase, Iterable<String> labels) {
  final source = normalizeCardOwner(phrase);
  if (source.length < 4 || source.length > 32) return null;
  var bestDistance = 3;
  String? best;
  for (final label in labels.toSet()) {
    final target = normalizeCardOwner(label);
    if (source == target) return null;
    final limit = target.length < 8 ? 1 : 2;
    if ((source.length - target.length).abs() > limit) continue;
    var previous = List.generate(target.length + 1, (i) => i);
    for (var i = 0; i < source.length; i++) {
      final next = [i + 1];
      for (var j = 0; j < target.length; j++) {
        final gap = previous[j] + (source[i] == target[j] ? 0 : 1);
        final insertion = next[j] + 1;
        final deletion = previous[j + 1] + 1;
        next.add([gap, insertion, deletion].reduce((a, b) => a < b ? a : b));
      }
      previous = next;
    }
    final distance = previous.last;
    if (distance > limit) continue;
    if (distance < bestDistance) {
      best = label;
      bestDistance = distance;
    } else if (distance == bestDistance) {
      best = null;
    }
  }
  return best;
}
