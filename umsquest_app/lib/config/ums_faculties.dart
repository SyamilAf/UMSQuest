import '../models/localized_text.dart';

/// UMS faculties a student can pick when registering. The English name is
/// what's saved on the profile; the Malay is the faculty's official name,
/// shown when the app is in Bahasa Melayu.
const umsFaculties = {
  'Faculty of Computing and Informatics': 'Fakulti Komputeran dan Informatik',
  'Faculty of Science and Natural Resources': 'Fakulti Sains dan Sumber Alam',
  'Faculty of Business, Economics and Accountancy': 'Fakulti Perniagaan, Ekonomi dan Perakaunan',
  'Faculty of Psychology and Education': 'Fakulti Psikologi dan Pendidikan',
  'Faculty of Food Science and Nutrition': 'Fakulti Sains Makanan dan Pemakanan',
  'Faculty of Engineering': 'Fakulti Kejuruteraan',
  'Faculty of Medicine and Health Sciences': 'Fakulti Perubatan dan Sains Kesihatan',
};

/// A saved faculty name in the app's language (unknown names as saved).
String facultyName(String english) => AppLanguage.pick(english, umsFaculties[english]);
