export const COLOR_BG = '#F6F3EC';
export const COLOR_CARD = '#FFFFFF';
export const COLOR_NAVY = '#123B36';
export const COLOR_NAVY_LIGHT = '#1E554D';
export const COLOR_TEXT = '#1C2A28';
export const COLOR_SECONDARY = '#687874';
export const COLOR_MUTED = '#9AA7A2';
export const COLOR_BORDER = '#E9E4D9';
export const COLOR_RED = '#C74F3F';
export const COLOR_RED_BG = '#FBEAE6';
export const COLOR_AMBER = '#B6762A';
export const COLOR_AMBER_BG = '#FBF1E1';
export const COLOR_GREEN = '#2F7D5B';
export const COLOR_GREEN_BG = '#E9F4ED';
export const COLOR_BLUE_BG = '#E8F0F1';
export const COLOR_BLUE = '#356B72';
export const COLOR_GOLD = '#D6A14A';
export const COLOR_CREAM = '#F6E7C8';
export const COLOR_SOFT = '#EEF3EF';
export const COLOR_SOFT_SAND = '#F8F0E1';

export function levelColor(level: string): string {
  if (level === 'high') {
    return COLOR_RED;
  }
  if (level === 'medium') {
    return COLOR_AMBER;
  }
  return COLOR_GREEN;
}

export function levelBg(level: string): string {
  if (level === 'high') {
    return COLOR_RED_BG;
  }
  if (level === 'medium') {
    return COLOR_AMBER_BG;
  }
  return COLOR_GREEN_BG;
}

export function levelLabel(level: string): string {
  if (level === 'high') {
    return '高风险';
  }
  if (level === 'medium') {
    return '中风险';
  }
  return '低风险';
}

// 综合安全分：分数越高越安全。
export function scoreColor(score: number): string {
  if (score >= 70) {
    return COLOR_GREEN;
  }
  if (score >= 40) {
    return COLOR_AMBER;
  }
  return COLOR_RED;
}

export function scoreLabel(score: number): string {
  if (score >= 70) {
    return '相对安全';
  }
  if (score >= 40) {
    return '需要留意';
  }
  return '风险偏高';
}

export function barColor(score: number): string {
  if (score >= 75) {
    return COLOR_RED;
  }
  if (score >= 50) {
    return COLOR_AMBER;
  }
  return COLOR_GREEN;
}