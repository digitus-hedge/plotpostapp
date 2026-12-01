import 'package:flutter_test/flutter_test.dart';
import 'package:plotpost/services/current_area.dart';

void main() {
  test('an area in the list wins over its district', () {
    expect(matchKeralaPlace(['Chevayur', 'Kozhikode', 'Kozhikode', 'Kerala']), 'Chevayur');
    expect(matchKeralaPlace([null, 'Kakkanad', 'Ernakulam', 'Kerala']), 'Kakkanad');
  });

  test('multi-word areas and different spelling/case', () {
    expect(matchKeralaPlace(['mavoor road', 'Kozhikode']), 'Mavoor Road');
    expect(matchKeralaPlace(['Sulthan Bathery', 'Wayanad']), 'Sulthan Bathery');
  });

  test('unknown area falls back to the district, including old names', () {
    expect(matchKeralaPlace(['Kunnamangalam', 'Kozhikode', 'Kerala']), 'Kozhikode');
    expect(matchKeralaPlace(['Some Street', 'Calicut', 'Kerala']), 'Kozhikode');
    expect(matchKeralaPlace(['Fort Kochi', 'Kochi', 'Kerala']), 'Ernakulam');
    expect(matchKeralaPlace(['', 'Trivandrum']), 'Thiruvananthapuram');
  });

  test('does not match part of a word', () {
    // "Tirur" must not match inside "Tirurangadi" by accident.
    expect(matchKeralaPlace(['Tirurangadi', 'Malappuram']), 'Malappuram');
  });

  test('outside the list gives null', () {
    expect(matchKeralaPlace(['Koramangala', 'Bengaluru', 'Karnataka']), isNull);
    expect(matchKeralaPlace([null, '']), isNull);
  });
}
