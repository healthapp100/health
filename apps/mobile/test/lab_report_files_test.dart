import 'package:flutter_test/flutter_test.dart';
import 'package:healthcare_platform/features/admin/labs_ops/lab_report_files.dart';
import 'package:healthcare_platform/features/admin/labs_ops/labs_ops_service.dart';
import 'package:healthcare_platform/models/enums.dart';

void main() {
  test('legacy url detection', () {
    expect(isLegacyReportUrl('https://x.test/a.pdf'), isTrue);
    expect(isLegacyReportUrl('HTTP://x.test/a.pdf'), isTrue);
    expect(isLegacyReportUrl('p1/o1/123_a.pdf'), isFalse);
  });

  test('content type and validation', () {
    expect(labReportContentType('a.PDF'), 'application/pdf');
    expect(labReportContentType('a.jpeg'), 'image/jpeg');
    expect(labReportContentType('a.png'), 'image/png');
    expect(labReportContentType('a.exe'), isNull);
    expect(validateLabReportFile('a.pdf', 100), isNull);
    expect(validateLabReportFile('a.pdf', labReportMaxBytes + 1), isNotNull);
    expect(validateLabReportFile('a.txt', 100), isNotNull);
    expect(validateLabReportFile('a.pdf', 0), isNotNull);
  });

  test('object path is sanitized', () {
    final path = labReportObjectPath(
      patientId: 'p',
      labOrderId: 'o',
      fileName: '../My Report (1).pdf',
      now: DateTime.fromMillisecondsSinceEpoch(5),
    );
    expect(path, 'p/o/5_My_Report_1_.pdf');
    expect(sanitizeReportFileName('...'), 'report');
  });

  test('status progression', () {
    expect(nextLabStatus(LabOrderStatus.ordered), LabOrderStatus.sampleCollected);
    expect(nextLabStatus(LabOrderStatus.inLab), LabOrderStatus.reported);
    expect(nextLabStatus(LabOrderStatus.reported), isNull);
    expect(nextLabStatus(LabOrderStatus.cancelled), isNull);
  });
}
