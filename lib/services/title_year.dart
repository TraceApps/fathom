/// "Title (Year)", once. Sonarr and Radarr already put the year in the
/// title of a show or film that shares its name with another ("Buang Hong
/// (2009)"); adding it again read "Buang Hong (2009) (2009)".
String titleWithYear(String title, int? year) {
  if (year == null || year <= 0) return title;
  if (title.trimRight().endsWith('($year)')) return title;
  return '$title ($year)';
}
