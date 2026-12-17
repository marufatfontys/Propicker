const GS = '\x1D';
const VARIABLE_AIS = { '10': 20, '21': 20 };
const FIXED_AIS = { '01': 14, '11': 6, '12': 6, '13': 6, '15': 6, '17': 6 };

export function looksLikeGs1(raw) {
  const s = String(raw ?? '').trim().replace(/^\]?(d2|q3|c1)/i, (m) => (m.startsWith(']') ? '' : m));
  if (/^\(01\)\d{14}/.test(s)) return true;
  return /^01\d{14}/.test(s);
}

export function normalizeExpiry(yymmdd) {
  const m = /^(\d{2})(\d{2})(\d{2})$/.exec(yymmdd);
  if (!m) return null;
  const yy = Number(m[1]);
  const mm = Number(m[2]);
  const dd = Number(m[3]);
  if (mm < 1 || mm > 12) return null;
  const year = 2000 + yy;
  const lastDay = dd === 0 ? new Date(year, mm, 0).getDate() : dd;
  if (dd !== 0 && (dd < 1 || dd > lastDay)) return null;
  return `${year}-${String(mm).padStart(2, '0')}-${String(lastDay).padStart(2, '0')}`;
}

export function todayIsoDate(nowMs = Date.now()) {
  const d = new Date(nowMs);
  const y = d.getFullYear();
  const m = String(d.getMonth() + 1).padStart(2, '0');
  const day = String(d.getDate()).padStart(2, '0');
  return `${y}-${m}-${day}`;
}

export function isExpired(isoDate, nowMs = Date.now()) {
  if (!isoDate || isoDate.length < 10) return false;
  return isoDate.slice(0, 10) < todayIsoDate(nowMs);
}

function findNextAi(s, from, maxLen, currentAi) {
  if (currentAi === '21') return s.length;
  const targetAi = currentAi === '10' ? '21' : '10';
  const limit = Math.min(from + maxLen, s.length - 2);
  for (let p = from + 1; p <= limit; p++) {
    if (s.slice(p, p + 2) === targetAi) return p;
  }
  return s.length;
}

export function parseGs1(raw) {
  let s = String(raw ?? '').trim();
  s = s.replace(/^](d2|q3|c1)/i, '');
  s = s.replace(/\s+/g, '');
  if (s.startsWith('(01)')) {
    const parts = [...s.matchAll(/\((\d{2})\)([^(]+)/g)];
    if (!parts.length) return null;
    s = parts
      .map((m, idx) => `${m[1]}${m[2]}${m[1] in VARIABLE_AIS && idx < parts.length - 1 ? GS : ''}`)
      .join('');
  }
  if (!/^01\d{14}/.test(s)) return null;

  const fields = {};
  let i = 0;
  while (i + 2 <= s.length) {
    const ai = s.slice(i, i + 2);
    if (!/^\d{2}$/.test(ai)) return null;
    i += 2;
    const fixedLen = FIXED_AIS[ai];
    if (fixedLen !== undefined) {
      if (i + fixedLen > s.length) return null;
      fields[ai] = s.slice(i, i + fixedLen);
      i += fixedLen;
    } else {
      const gsPos = s.indexOf(GS, i);
      if (gsPos !== -1) {
        fields[ai] = s.slice(i, gsPos);
        i = gsPos + 1;
      } else {
        const end = findNextAi(s, i, VARIABLE_AIS[ai] ?? 20, ai);
        fields[ai] = s.slice(i, end);
        i = end;
      }
    }
  }

  if (!/^\d{14}$/.test(fields['01'] ?? '')) return null;
  if (!fields['17']) return null;
  const expiry = normalizeExpiry(fields['17']);
  if (!expiry) return null;
  const batch = fields['10'] ?? '';
  const serial = fields['21'] ?? '';
  if (!batch || !serial) return null;

  return { gtin: fields['01'], batch, expiry, serial };
}

export function gs1CheckDigit(base13) {
  let sum = 0;
  for (let i = 0; i < 13; i++) {
    sum += Number(base13[i]) * (i % 2 === 0 ? 3 : 1);
  }
  return String((10 - (sum % 10)) % 10);
}

export function makeSyntheticGtin14(productId) {
  const base13 = `09506000${String(productId).padStart(5, '0')}`;
  return `${base13}${gs1CheckDigit(base13)}`;
}

export function buildGs1String(gtin, expiryIso, batch, serial) {
  const yymmdd = expiryIso.slice(2, 4) + expiryIso.slice(5, 7) + expiryIso.slice(8, 10);
  return `01${gtin}17${yymmdd}10${batch}${GS}21${serial}`;
}

export function buildGs1HumanReadable(gtin, expiryIso, batch, serial) {
  const yymmdd = expiryIso.slice(2, 4) + expiryIso.slice(5, 7) + expiryIso.slice(8, 10);
  return `(01)${gtin}(17)${yymmdd}(10)${batch}(21)${serial}`;
}
