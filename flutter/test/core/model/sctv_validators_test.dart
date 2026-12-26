import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:sctv_mobile/core/model/model.dart';

void main() {
  group('upstream constants', () {
    test('match verified SCTV origins and safety limits', () {
      expect(sctvApiOrigin, 'https://gw.scgchc.com');
      expect(sctvRefererOrigin, 'https://kscgc.scgchc.com/');
      expect(sctvMaxMetadataBytes, 2 * 1024 * 1024);
    });
  });

  group('validateEntityId', () {
    test(
      'accepts 19-digit Snowflake IDs, underscores, hyphens, and 64-char IDs',
      () {
        expect(validateEntityId('1916834567890123456'), isTrue);
        expect(validateEntityId('prog_01-ABC'), isTrue);
        expect(validateEntityId('a' * 64), isTrue);
      },
    );

    test(
      'rejects empty strings, traversal, whitespace, control chars, and >64 chars',
      () {
        const invalidIds = <String>[
          '',
          '../',
          '../etc',
          'a/b',
          'has space',
          'id\n',
          'id?x=1',
        ];

        for (final invalidId in invalidIds) {
          expect(
            validateEntityId(invalidId),
            isFalse,
            reason: 'Expected rejection for "$invalidId"',
          );
        }

        expect(validateEntityId('a' * 65), isFalse);
      },
    );
  });

  group('isTrustedMediaUrl', () {
    test('accepts trusted apex/subdomain hosts with default ports', () {
      const trustedUrls = <String>[
        'https://fscgc.scgchc.com/a.mp4',
        'http://h264.sctv-tf.com/old.mp4',
        'https://scgchc.com/a.mp4',
        'https://sctv-tf.com/a.mp4',
        'https://fscgc.scgchc.com:443/a.mp4',
        'http://h264.sctv-tf.com:80/a.mp4',
        'HTTPS://FSCGC.SCGCHC.COM/a.mp4',
      ];

      for (final url in trustedUrls) {
        expect(
          isTrustedMediaUrl(url),
          isTrue,
          reason: 'Expected trust for "$url"',
        );
      }
    });

    test(
      'rejects spoofing, non-default ports, userinfo, IP literals, backslashes, and non-http schemes',
      () {
        const untrustedUrls = <String?>[
          null,
          '',
          'evil.scgchc.com.attacker.com',
          'https://evil.scgchc.com.attacker.com/a.mp4',
          'https://evilscgchc.com/a.mp4',
          'https://fscgc.scgchc.com:8443/a.mp4',
          'http://h264.sctv-tf.com:443/a.mp4',
          'https://fscgc.scgchc.com:/a.mp4',
          'https://user@scgchc.com/a.mp4',
          'https://user:pass@fscgc.scgchc.com/a.mp4',
          'https://@fscgc.scgchc.com/a.mp4',
          'https://fscgc.scgchc.com@evil.com/a.mp4',
          'http://127.0.0.1/a.mp4',
          'http://[::1]/a.mp4',
          r'https://fscgc.scgchc.com\@evil.com/a.mp4',
          r'https://fscgc.scgchc.com\a.mp4',
          'file:///etc/passwd',
          'ftp://fscgc.scgchc.com/a.mp4',
          'javascript:alert(1)',
          'https://fscgc.scgchc.com./a.mp4',
          'https://.scgchc.com/a.mp4',
          'https://a..scgchc.com/a.mp4',
          ' https://fscgc.scgchc.com/a.mp4',
          'https://fscgc.scgchc.com/a.mp4 ',
          'https://fscgc.scgchc.com/a\n.mp4',
          'https:///a.mp4',
        ];

        for (final url in untrustedUrls) {
          expect(
            isTrustedMediaUrl(url),
            isFalse,
            reason: 'Expected rejection for "$url"',
          );
        }
      },
    );
  });

  group('normalizeCoverUrl', () {
    test(
      'resolves single-slash relative paths against default image origin',
      () {
        expect(
          normalizeCoverUrl('/sctv/img.jpg'),
          'https://kscgc.scgchc.com/sctv/img.jpg',
        );
        expect(
          normalizeCoverUrl('  /sctv/img.jpg  '),
          'https://kscgc.scgchc.com/sctv/img.jpg',
        );
      },
    );

    test('preserves trusted absolute http and https URLs', () {
      expect(
        normalizeCoverUrl('https://kscgc.scgchc.com/sctv/img.jpg'),
        'https://kscgc.scgchc.com/sctv/img.jpg',
      );
      expect(
        normalizeCoverUrl('http://h264.sctv-tf.com/img.jpg'),
        'http://h264.sctv-tf.com/img.jpg',
      );
    });

    test(
      'rejects protocol-relative, backslash-relative, untrusted, empty, and malformed URLs',
      () {
        const rejectedUrls = <String?>[
          null,
          '',
          '   ',
          '//evil.com/a.jpg',
          r'/\evil.com/a.jpg',
          'https://evil.com/a.jpg',
          'https://evil.scgchc.com.attacker.com/a.jpg',
          'https://fscgc.scgchc.com:8443/a.jpg',
          'https://user@kscgc.scgchc.com/a.jpg',
          'http://127.0.0.1/a.jpg',
          'file:///tmp/a.jpg',
          'ftp://kscgc.scgchc.com/a.jpg',
          'javascript:alert(1)',
          'not-a-url',
          'https://kscgc.scgchc.com/\nfoo.jpg',
        ];

        for (final rawUrl in rejectedUrls) {
          expect(
            normalizeCoverUrl(rawUrl),
            isNull,
            reason: 'Expected null for "$rawUrl"',
          );
        }
      },
    );
  });

  group('sanitizeVideoFilename', () {
    test(
      'formats date prefix and collapses full-width and repeated spaces',
      () {
        expect(
          sanitizeVideoFilename(
            title: '四川\u3000\u3000新闻   联播\u30002026',
            date: '2026-12-25',
          ),
          '2026-12-25_四川 新闻 联播 2026.mp4',
        );
        expect(sanitizeVideoFilename(title: '四川新闻联播'), '四川新闻联播.mp4');
      },
    );

    test(
      'strips illegal path and control characters and trims edge dots/spaces',
      () {
        expect(
          sanitizeVideoFilename(
            title: ' . 新闻/\\:*?"<>|联播\u0000\n\r\u001F\u007F直播 .. ',
            date: '2026-12-25',
          ),
          '2026-12-25_新闻联播直播.mp4',
        );
      },
    );

    test(
      'falls back to video.mp4 or <date>_video.mp4 when title sanitizes to empty',
      () {
        expect(sanitizeVideoFilename(title: ''), 'video.mp4');
        expect(sanitizeVideoFilename(title: '///:*?"<>|...'), 'video.mp4');
        expect(
          sanitizeVideoFilename(title: '   ', date: '2026-12-25'),
          '2026-12-25_video.mp4',
        );
      },
    );

    test(
      'strips unpaired UTF-16 surrogates without leaving edge dots or replacement chars',
      () {
        final result = sanitizeVideoFilename(
          title: '新闻\uD800联播\uDC00',
          date: '2026-12-25',
        );
        expect(result, '2026-12-25_新闻联播.mp4');
        expect(result.contains('\uFFFD'), isFalse);
        expect(sanitizeVideoFilename(title: '\uD800.abc'), 'abc.mp4');
        expect(sanitizeVideoFilename(title: 'abc.\uDC00'), 'abc.mp4');
      },
    );

    test(
      'clamps long multi-byte Chinese titles to <= 180 UTF-8 bytes without splitting characters',
      () {
        final filename = sanitizeVideoFilename(
          title: '王' * 120,
          date: '2026-12-25',
        );
        final utf8Bytes = utf8.encode(filename);

        expect(filename, startsWith('2026-12-25_'));
        expect(filename, endsWith('.mp4'));
        expect(utf8Bytes.length, lessThanOrEqualTo(180));
        expect(filename.contains('\uFFFD'), isFalse);

        final stem = filename.substring(
          '2026-12-25_'.length,
          filename.length - '.mp4'.length,
        );
        expect(stem.runes.every((rune) => rune == '王'.runes.first), isTrue);
      },
    );

    test(
      'clamps 4-byte emoji surrogate pairs to <= 180 UTF-8 bytes without splitting pairs',
      () {
        const emoji = '\uD83C\uDFAC'; // 🎬 (U+1F3AC)
        final filename = sanitizeVideoFilename(
          title: emoji * 60,
          date: '2026-12-25',
        );
        final utf8Bytes = utf8.encode(filename);

        expect(filename, startsWith('2026-12-25_'));
        expect(filename, endsWith('.mp4'));
        expect(utf8Bytes.length, lessThanOrEqualTo(180));
        expect(filename.contains('\uFFFD'), isFalse);

        final stem = filename.substring(
          '2026-12-25_'.length,
          filename.length - '.mp4'.length,
        );
        expect(stem.length.isEven, isTrue);
        expect(stem.runes.every((rune) => rune == 0x1F3AC), isTrue);
      },
    );
  });
}
