// Disease information + treatment lookup, ported from the original LeafScan
// web frontend (frontend/src/App.jsx → DISEASE_INFO and findDiseaseInfo).
// Stored inside the app, so it works with no internet connection.

class DiseaseInfo {
  final String what;
  final String spread;
  final String crops;
  final String treatment;
  const DiseaseInfo(this.what, this.spread, this.crops, this.treatment);
}

const Map<String, DiseaseInfo> diseaseInfo = {
  'Early_blight': DiseaseInfo(
    'A fungal disease caused by Alternaria solani producing dark concentric lesions on older leaves.',
    'Spreads through infected plant debris, contaminated soil, and water splash.',
    'Tomatoes, potatoes.',
    'Apply chlorothalonil or mancozeb fungicide. Remove infected leaves promptly. Avoid overhead watering.',
  ),
  'Late_blight': DiseaseInfo(
    'A water mold disease caused by Phytophthora infestans. Responsible for the 1840s Irish Potato Famine.',
    'Spreads rapidly in cool wet conditions through airborne sporangia.',
    'Tomatoes, potatoes.',
    'Apply copper-based fungicide. Improve air circulation. Destroy infected plants.',
  ),
  'Bacterial_spot': DiseaseInfo(
    'A bacterial infection by Xanthomonas species causing dark water-soaked lesions on leaves and fruit.',
    'Spreads through rain splash, contaminated seeds, and warm humid conditions.',
    'Tomatoes, peppers, peaches, plums.',
    'Apply copper-based bactericide. Remove infected plant parts. Avoid working with wet plants.',
  ),
  'Apple_scab': DiseaseInfo(
    'A fungal disease caused by Venturia inaequalis creating dark, scabby lesions on leaves and fruit.',
    'Wind-borne ascospores released from fallen infected leaves in spring.',
    'Apples, pears, crabapples.',
    'Apply fungicide at petal fall. Prune for air circulation. Clean up fallen leaves.',
  ),
  'Black_rot': DiseaseInfo(
    'A fungal disease caused by Guignardia bidwellii producing dark expanding lesions and fruit mummification.',
    'Rain splash from overwintering mummified fruit and infected canes.',
    'Grapes, cabbage, cruciferous vegetables.',
    'Apply copper-based fungicide. Prune infected areas. Improve drainage.',
  ),
  'Cedar_apple_rust': DiseaseInfo(
    'A fungal disease caused by Gymnosporangium juniperi-virginianae creating bright orange spots on apple leaves.',
    'Requires two host plants (apple and juniper/cedar). Spores travel via wind.',
    'Apples, crabapples, junipers, eastern red cedar.',
    'Apply myclobutanil fungicide. Remove nearby juniper plants.',
  ),
  'Powdery_mildew': DiseaseInfo(
    'A fungal disease creating a white powdery coating on leaf surfaces that inhibits photosynthesis.',
    'Airborne spores. Thrives in warm days, cool nights, and moderate humidity.',
    'Cucurbits, grapes, roses, cereals.',
    'Apply potassium bicarbonate or neem oil. Improve air circulation.',
  ),
  'Septoria_leaf_spot': DiseaseInfo(
    'A fungal disease caused by Septoria lycopersici creating small circular spots with dark borders.',
    'Rain splash from infected soil and debris. Favored by warm, wet conditions.',
    'Tomatoes, occasionally other solanaceous crops.',
    'Apply copper or sulfur fungicide. Mulch around base. Remove lower infected leaves.',
  ),
  'Leaf_Mold': DiseaseInfo(
    'A fungal disease caused by Passalora fulva creating yellowish spots on upper leaf surfaces.',
    'Airborne spores in high humidity greenhouse environments.',
    'Tomatoes (primarily greenhouse-grown).',
    'Improve ventilation. Apply copper fungicide. Reduce humidity.',
  ),
  'Target_Spot': DiseaseInfo(
    'A fungal disease caused by Corynespora cassiicola creating concentric ring lesions on leaves.',
    'Rain splash and wind. Thrives in warm, humid conditions.',
    'Tomatoes, soybeans, cotton, cucumbers.',
    'Apply chlorothalonil or mancozeb. Remove affected leaves.',
  ),
  'Common_rust': DiseaseInfo(
    'A fungal disease caused by Puccinia sorghi creating raised reddish-brown pustules on both leaf surfaces.',
    'Spores travel long distances via wind. Favored by cool, moist conditions.',
    'Corn (maize), sweet corn.',
    'Apply sulfur fungicide early. Remove infected debris after season.',
  ),
  'Northern_Leaf_Blight': DiseaseInfo(
    'A fungal disease caused by Exserohilum turcicum producing long elliptical grayish-green lesions.',
    'Wind-borne spores from infected crop residue.',
    'Corn (maize), sorghum.',
    'Use resistant hybrids. Apply foliar fungicides. Rotate crops.',
  ),
  'Haunglongbing': DiseaseInfo(
    'Also known as citrus greening — a devastating bacterial disease that is incurable once established.',
    'Transmitted by the Asian citrus psyllid insect. Can also spread through grafting.',
    'All citrus species (oranges, lemons, limes, grapefruit).',
    'Remove infected trees. Control psyllid vectors with insecticide.',
  ),
  'Leaf_scorch': DiseaseInfo(
    'A condition causing browning and death of leaf margins due to environmental stress or bacterial infection.',
    'Environmental stress (drought, wind) or bacterial Xylella fastidiosa via leafhoppers.',
    'Strawberries, shade trees, many ornamentals.',
    'Ensure adequate watering. Mulch roots. Provide partial shade if possible.',
  ),
  'Spider_mites': DiseaseInfo(
    'Tiny arachnid pests that feed on plant cell contents causing stippled, yellowed leaves.',
    'Wind, contaminated plants, and tools. Thrive in hot, dry conditions.',
    'Tomatoes, beans, strawberries, many ornamentals.',
    'Apply neem oil or insecticidal soap. Increase humidity around plants.',
  ),
  'Tomato_mosaic_virus': DiseaseInfo(
    'A viral disease causing mottled light and dark green patterns on leaves with distortion.',
    'Transmitted mechanically through tools, hands, and contaminated seeds.',
    'Tomatoes, peppers, many solanaceous crops.',
    'Remove infected plants. Disinfect tools. Use resistant varieties.',
  ),
  'Tomato_Yellow_Leaf_Curl_Virus': DiseaseInfo(
    'A viral disease (TYLCV) causing severe leaf curling, yellowing, and stunted growth.',
    'Transmitted by whiteflies (Bemisia tabaci). Once infected, plants cannot be cured.',
    'Tomatoes, peppers, beans.',
    'Control whiteflies with insecticidal soap. Remove infected plants.',
  ),
  'Esca': DiseaseInfo(
    'A complex fungal wood disease of grapevines also known as Black Measles.',
    'Enters through pruning wounds. Fungi colonize the wood over multiple years.',
    'Grapes.',
    'No chemical cure. Prune affected areas. Maintain vine health.',
  ),
  'Cercospora_leaf_spot': DiseaseInfo(
    'A fungal disease causing small greyish spots with darker borders on leaves.',
    'Wind and water splash. Thrives in warm humid environments.',
    'Corn, beets, many vegetables.',
    'Apply fungicide containing azoxystrobin. Rotate crops. Remove debris.',
  ),
  'Other_leaf': DiseaseInfo(
    'This does not look like a tomato, potato or bell pepper leaf, so LeafDoc cannot check it for disease.',
    'N/A',
    'LeafDoc checks tomato, potato and bell pepper only.',
    'Scan one leaf of a tomato, potato or bell pepper plant. If it IS one of these, retake the photo closer, in good light, with the leaf filling the frame.',
  ),
  'healthy': DiseaseInfo(
    'No disease detected. The plant appears to be in good health.',
    'N/A',
    'N/A',
    'Continue regular monitoring and good agricultural practices.',
  ),
  'default': DiseaseInfo(
    'A condition affecting the plant caused by fungal, bacterial or viral pathogens.',
    'Can spread through water, air, contaminated soil or infected plant material.',
    'Various crops depending on the specific pathogen.',
    'Consult a certified agronomist for the correct treatment plan.',
  ),
};

/// Same loose matching as LeafScan's findDiseaseInfo(): "Early_blight",
/// "Early blight" and "early_blight" all find the Early_blight entry.
DiseaseInfo findDiseaseInfo(String? condition) {
  if (condition == null || condition.isEmpty) return diseaseInfo['default']!;
  final lower = condition.toLowerCase();
  if (lower.contains('healthy')) return diseaseInfo['healthy']!;
  if (lower == 'other_leaf') return diseaseInfo['Other_leaf']!;
  for (final entry in diseaseInfo.entries) {
    if (entry.key == 'default' || entry.key == 'healthy') continue;
    final key = entry.key.toLowerCase();
    if (lower.contains(key) || lower.replaceAll(' ', '_').contains(key) || key.contains(lower.replaceAll(' ', '_'))) {
      return entry.value;
    }
  }
  return diseaseInfo['default']!;
}

/// Splits a PlantVillage label into display parts:
/// "Pepper,_bell___Bacterial_spot" → plant "Pepper bell", condition "Bacterial spot".
/// "Other_leaf" → plant "Not tomato, potato or pepper", condition "Not a supported leaf", isOther true.
({String plant, String condition, String rawCondition, bool isHealthy, bool isOther}) parseLabel(String raw) {
  if (raw == 'Other_leaf') {
    return (
      plant: 'Not tomato, potato or pepper',
      condition: 'Not a supported leaf',
      rawCondition: 'Other_leaf',
      isHealthy: false,
      isOther: true,
    );
  }
  final parts = raw.split('___');
  final plant = parts[0].replaceAll(',_', ' ').replaceAll('_', ' ').trim();
  final rawCondition = parts.length > 1 ? parts[1] : 'Unknown';
  var condition = rawCondition.replaceAll('_', ' ').trim();
  if (condition.isNotEmpty) condition = condition[0].toUpperCase() + condition.substring(1);
  return (
    plant: plant,
    condition: condition,
    rawCondition: rawCondition,
    isHealthy: rawCondition.toLowerCase().contains('healthy'),
    isOther: false,
  );
}

/// Confidence explainer, ported from LeafScan's getConfidenceExplainer().
enum ConfidenceTone { high, mid, low, veryLow }

({ConfidenceTone tone, String text}) confidenceExplainer(double confidence, bool isHealthy) {
  if (confidence >= 80) {
    return (
      tone: ConfidenceTone.high,
      text: isHealthy
          ? 'The model is highly confident this plant is healthy. No further action needed.'
          : 'The model is highly confident disease is present. Immediate treatment is recommended.',
    );
  } else if (confidence >= 60) {
    return (
      tone: ConfidenceTone.mid,
      text:
          'The model is reasonably confident in this diagnosis. Consider retaking the photo in better lighting to confirm.',
    );
  } else if (confidence >= 40) {
    return (
      tone: ConfidenceTone.low,
      text:
          'Moderate uncertainty detected. Try a closer, well-lit photo of a single leaf on a plain background for a stronger result.',
    );
  }
  return (
    tone: ConfidenceTone.veryLow,
    text:
        'The model is uncertain about this diagnosis. The image may be unclear, too dark, or not a leaf. Please retake the photo.',
  );
}

/// What the colour health check means, for each status the ESP32 can return.
({String title, String advice}) leafHealthText(String status) => switch (status) {
  'green' => (title: 'Looks healthy', advice: 'Mostly green, with no obvious yellow or brown areas.'),
  'patches' => (
    title: 'Some yellow or brown patches',
    advice:
        'Could be early stress, an insect bite, sun scorch or a leaf-spot disease. '
        'Check this leaf and the ones next to it again in a few days.',
  ),
  'yellowing' => (
    title: 'Leaf is yellowing',
    advice:
        'Common causes: too much or too little water, a lack of nutrients (often nitrogen), '
        'too little light, or simply an old leaf. Check the soil moisture first.',
  ),
  'dried' => (
    title: 'Leaf looks dried or dying',
    advice:
        'Mostly brown. Possible causes: not enough water, heat or sun scorch, or an old leaf '
        'dying off. Some plants (like crotons) have naturally red-brown leaves; then this is normal.',
  ),
  _ => (
    title: 'Couldn\'t find the leaf',
    advice: 'There is too little leaf colour in the middle of the photo. Fill the frame with one leaf.',
  ),
};
