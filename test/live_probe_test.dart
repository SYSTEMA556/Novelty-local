import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:novelty/aozora/aozora_catalog.dart';
import 'package:novelty/aozora/aozora_certificate.dart';
import 'package:novelty/aozora/aozora_providers.dart';
import 'package:novelty/aozora/aozora_text.dart';

void main() {
  for (final (name, context) in [
    ('A 大元が無い・直す前', SecurityContext(withTrustedRoots: false)),
    ('B 大元が無い・直した後', aozoraSecurityContext(withTrustedRoots: false)),
    ('C ふつう・直した後', null),
  ]) {
    test(name, () async {
      final client = AozoraClient(context: context);
      try {
        final works = parseAozoraCatalogZip(
          await client.download(aozoraCatalogUrl),
        );
        final w = works.firstWhere((w) => w.id == '001567');
        final text = readAozoraZip(await client.download(w.textUrl));
        print('PROBE $name OK works=${works.length} ${w.title}=${text.length}');
      } on Object catch (e) {
        print('PROBE $name NG ${aozoraErrorMessage(e)} / '
            '${'$e'.replaceAll('\n', ' ')}');
      }
    }, timeout: const Timeout(Duration(minutes: 4)));
  }
}
