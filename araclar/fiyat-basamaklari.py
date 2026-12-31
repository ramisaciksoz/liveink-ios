#!/usr/bin/env python3
"""SORU125 (Hat MG): App Store'un Türkiye (TRY) fiyat basamaklarını okur — yalnız OKUR, hiçbir şey değiştirmez.

Neden: abonelik fiyatı App Store Connect'te serbest yazılamaz, Apple'ın basamaklarından seçilir. LiveInk'in fiyatlarına
(srv/uyelik.js KATALOG — 249 / 399 / 125 / 1.250 / 350 / 3.500 / 700 / 7.000 TL) en yakın basamakları bulup Ramis'e sormak için.
Gizli bilgiler yalnız ortam değişkeninden gelir (GitHub Secrets): ASC_KEY_ID, ASC_ISSUER_ID, ASC_KEY_P8. Çıktıya gizli bilgi yazılmaz.
Çıktı: sonuc/fiyat-TUR.json (bütün basamaklar) + sonuc/fiyat-ozet.txt (her fiyatın altındaki / üstündeki basamaklar).
"""
import json
import os
import pathlib
import sys
import time

import jwt
import requests

API = 'https://api.appstoreconnect.apple.com'
KOK = pathlib.Path(__file__).resolve().parent.parent
SONUC = pathlib.Path(os.environ.get('SONUC', KOK / 'sonuc'))
SONUC.mkdir(parents=True, exist_ok=True)
KIMLIK = next(l.split(':', 1)[1].split('#')[0].strip().strip('"') for l in (KOK / 'project.yml').read_text().splitlines() if l.strip().startswith('LIVEINK_KIMLIK:'))
HEDEFLER = [('notdefteri.6ay', 249), ('notdefteri.1yil', 399), ('ogrenci.aylik', 125), ('ogrenci.yillik', 1250),
            ('hoca.aylik', 350), ('hoca.yillik', 3500), ('hocapro.aylik', 700), ('hocapro.yillik', 7000)]
satirlar = []


def yaz(*p):
    s = ' '.join(str(x) for x in p)
    print(s, flush=True)
    satirlar.append(s)


def belirtec():
    simdi = int(time.time())
    return jwt.encode({'iss': os.environ['ASC_ISSUER_ID'], 'iat': simdi, 'exp': simdi + 1100, 'aud': 'appstoreconnect-v1'},
                      os.environ['ASC_KEY_P8'], algorithm='ES256', headers={'kid': os.environ['ASC_KEY_ID'], 'typ': 'JWT'})


def al(yol):
    url = yol if yol.startswith('http') else API + yol
    for deneme in range(4):
        y = requests.get(url, headers={'Authorization': 'Bearer ' + belirtec()}, timeout=60)
        if y.status_code in (429, 500, 502, 503, 504) and deneme < 3:
            time.sleep(3 * (deneme + 1))
            continue
        break
    if y.status_code >= 400:
        yaz(f'! GET {url.split("?")[0]} → {y.status_code} {y.text[:300]}')
        return None
    return y.json()


def hepsi(yol):
    sonuc, url = [], yol
    while url:
        d = al(url)
        if not d:
            break
        sonuc += d.get('data', [])
        url = (d.get('links') or {}).get('next')
    return sonuc


def main():
    d = al(f'/v1/apps?filter[bundleId]={KIMLIK}')
    if not d or not d.get('data'):
        yaz('uygulama bulunamadı:', KIMLIK)
        return 1
    app = d['data'][0]['id']
    yaz('uygulama', KIMLIK, app)
    gruplar = hepsi(f'/v1/apps/{app}/subscriptionGroups')
    yaz('abonelik grubu sayısı:', len(gruplar), [g.get('attributes', {}).get('referenceName') for g in gruplar])
    noktalar = hepsi(f'/v1/apps/{app}/appPricePoints?filter[territory]=TUR&limit=200')
    fiyatlar = []
    for n in noktalar:
        a = n.get('attributes') or {}
        try:
            fiyatlar.append({'fiyat': float(a.get('customerPrice')), 'gelir': float(a.get('proceeds') or 0)})
        except (TypeError, ValueError):
            pass
    fiyatlar.sort(key=lambda x: x['fiyat'])
    (SONUC / 'fiyat-TUR.json').write_text(json.dumps(fiyatlar, ensure_ascii=False))
    yaz('TRY basamak sayısı:', len(fiyatlar))
    if not fiyatlar:
        return 1
    for ad, hedef in HEDEFLER:
        alt = [f for f in fiyatlar if f['fiyat'] <= hedef][-3:]
        ust = [f for f in fiyatlar if f['fiyat'] > hedef][:3]
        yaz(f'{ad} {hedef} TL → altı: {[f["fiyat"] for f in alt]} · üstü: {[f["fiyat"] for f in ust]} · gelir (altı): {[f["gelir"] for f in alt]}')
    adimlar = sorted({round(b['fiyat'] - a['fiyat'], 2) for a, b in zip(fiyatlar, fiyatlar[1:]) if 100 <= a['fiyat'] <= 8000})
    yaz('100–8000 TL arası adım büyüklükleri:', adimlar[:20])
    return 0


if __name__ == '__main__':
    kod = 1
    try:
        kod = main()
    finally:
        (SONUC / 'fiyat-ozet.txt').write_text('\n'.join(satirlar) + '\n')
    sys.exit(kod)
