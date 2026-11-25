// Districts and their areas, used by Filters and New Post, so a listing's
// place is always spelled the same way ("Chevayur, Kozhikode") and the
// filters find it. Add areas here and both screens get them.
const Map<String, List<String>> keralaLocalities = {
  'Kozhikode': [
    'Nadakkavu',
    'Eranhipalam',
    'West Hill',
    'Chevayur',
    'Mavoor Road',
    'Mananchira',
    'Civil Station',
    'Beach Road',
    'Feroke',
    'Kallai',
  ],
  'Ernakulam': [
    'Kakkanad',
    'Edappally',
    'Vytilla',
    'Kaloor',
    'Aluva',
    'Palarivattom',
    'Panampilly Nagar',
  ],
  'Thiruvananthapuram': [
    'Technopark',
    'Pattom',
    'Kowdiar',
    'Vellayambalam',
    'Kesavadasapuram',
    'Sasthamangalam',
  ],
  'Malappuram': [
    'Manjeri',
    'Perinthalmanna',
    'Tirur',
    'Kottakkal',
    'Nilambur',
    'Ponnani',
  ],
  'Thrissur': [
    'Swaraj Round',
    'Ollur',
    'Punkunnam',
    'Ayyanthole',
    'Chalakkudy',
  ],
  'Wayanad': [
    'Kalpetta',
    'Sulthan Bathery',
    'Mananthavady',
    'Meppadi',
  ],
};

const String defaultDistrict = 'Kozhikode';

/// "All Kozhikode", the choice that means the whole district.
String allOf(String district) => 'All $district';

/// The district an area belongs to, or null.
String? districtOf(String locality) {
  for (final entry in keralaLocalities.entries) {
    if (entry.key == locality || entry.value.contains(locality)) return entry.key;
  }
  return null;
}
