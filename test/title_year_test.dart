import 'package:fathom/services/title_year.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('the year is added once', () {
    expect(titleWithYear('Ted Lasso', 2020), 'Ted Lasso (2020)');
    // Sonarr names a show that shares its name with the year already.
    expect(titleWithYear('Buang Hong (2009)', 2009), 'Buang Hong (2009)');
    // A different year in the name is part of the name.
    expect(titleWithYear('Doctor Who (2005)', 2023), 'Doctor Who (2005) (2023)');
    expect(titleWithYear('Dune', null), 'Dune');
    expect(titleWithYear('Dune', 0), 'Dune');
  });
}
