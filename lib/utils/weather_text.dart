/// Short Chinese label for an Open-Meteo WMO weather code.
String weatherLabel(int code) {
  switch (code) {
    case 0:
      return '晴';
    case 1:
      return '大部晴朗';
    case 2:
      return '多云';
    case 3:
      return '阴';
    case 45:
    case 48:
      return '雾';
    case 51:
    case 53:
    case 55:
    case 56:
    case 57:
      return '毛毛雨';
    case 61:
    case 80:
      return '小雨';
    case 63:
    case 81:
      return '中雨';
    case 65:
    case 82:
      return '大雨';
    case 66:
    case 67:
      return '冻雨';
    case 71:
    case 73:
    case 75:
    case 77:
    case 85:
    case 86:
      return '雪';
    case 95:
    case 96:
    case 99:
      return '雷雨';
    default:
      return '天气';
  }
}
