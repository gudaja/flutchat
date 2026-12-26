# Licencje bibliotek natywnych w paczkach flutchat (PUB-14)

Stan na 2026-12-24, wersje z `pubspec.lock`. To zebrane fakty ze źródłami, **nie porada prawna**
ani uzasadnienie wyboru licencji: właściciel wybrał MIT (PUB-04, plik `LICENSE`). Ścieżki `pakiet-wersja/…` oznaczają
pliki pakietu w pamięci podręcznej pub (`.pub-cache/hosted/pub.dev/`), do sprawdzenia po
`flutter pub get`. Licencje pakietów Darta, fontów i ikon opisuje raport
[f32](raporty/f32-blokada-i-logowanie-firmowe.md) (223 pakiety, żaden GPL ani LGPL; `dbus` i `nm`
na MPL-2.0) i ekran „O programie”.

## Wnioski w skrócie

| Platforma | Co trafia do paczki | Licencja kompilacji | Pewność |
|---|---|---|---|
| Linux | nic: libmpv, FFmpeg, WebKitGTK, GTK, libsecret z systemu (ładowane dynamicznie) | LGPL bibliotek systemowych, rozprowadza je dystrybucja | wysoka |
| Android | libmpv + FFmpeg 6.0 i inne, statycznie w `libmpv.so` (jar na ABI) | **LGPL** (mpv `-Dgpl=false`, FFmpeg `--disable-gpl --disable-nonfree --enable-version3` → LGPL-3.0+) | wysoka (przepis budowania jawny) |
| iOS, macOS | 18 osobnych dynamicznych frameworków (Mpv, Avcodec…, Mbedtls…) | **LGPL** (te same opcje) | wysoka (przepis jawny) |
| Windows | jeden `libmpv-2.dll` z FFmpeg i resztą statycznie; do tego `ANGLE.7z` | **LGPL** (te same opcje) | wysoka (przepis odnaleziony, zgodny z DLL) |
| BoringSSL (webcrypto, wszystkie platformy natywne) | `libbssl_dart` | **Apache-2.0** (od 2025-02-03; bez starych warunków OpenSSL/SSLeay) | wysoka |

Żadna z gotowych paczek media_kit nie zawiera plików `LICENSE`, `COPYING` ani `NOTICE`; teksty
licencji i informacje o źródłach trzeba dołączyć samemu.

## media_kit: skąd biorą się biblioteki

Pakiety `media_kit` 1.2.6, `media_kit_video` 2.0.1, `media_kit_libs_video` 1.0.7 (same w sobie na
MIT) pobierają gotowe biblioteki przy budowaniu.

### Android

- Źródło: `media_kit_libs_android_video-1.3.8/android/build.gradle` pobiera
  `default-{arm64-v8a,armeabi-v7a,x86_64,x86}.jar` z wydania **v1.1.7** repozytorium
  `github.com/media-kit/libmpv-android-video-build` (commit `fe8c3ac1`), sprawdzając sumy MD5.
- Przepis: `buildscripts/scripts/mpv.sh` (`-Dgpl=false`), `buildscripts/flavors/default.sh`
  (FFmpeg `--disable-gpl --disable-nonfree --enable-version3 --enable-static`). Biblioteki x264,
  libvpx, vorbis są tylko w nieużywanym wariancie `encoders-gpl`.
- Zawartość (z `include/depinfo.sh`): mpv v0.36.0-549-g78d43740f5, FFmpeg 6.0, libass 0.17.1
  (ISC), harfbuzz 7.2.0 (Old MIT), fribidi 1.0.12 (LGPL-2.1+), freetype 2.13.0 (FTL albo GPLv2),
  mbedtls 3.4.0 (Apache-2.0), dav1d 1.2.0 (BSD-2), libxml2 2.10.3 (MIT). Wszystko statycznie w
  `libmpv.so`. Do tego `libmediakitandroidhelper.so` (licencji nie sprawdziłem).

### iOS i macOS

- Źródło: `media_kit_libs_ios_video-1.1.4` (Makefile) i `media_kit_libs_macos_video-1.1.4`
  pobierają `libmpv-xcframeworks_v0.6.0_{ios,macos}-universal-video-default.tar.gz` z wydania
  **v0.6.0** repozytorium `github.com/media-kit/libmpv-darwin-build` (commit `4286f555`), sumy
  SHA-256 przypięte (`a95bc185…` iOS, `84d2ad98…` macOS).
- Przepis: `scripts/mpv/build.sh` (`-Dgpl=false`), `scripts/ffmpeg/meson.build` (wariant domyślny
  `--enable-version3`, opcje gpl i nonfree zakomentowane).
- Zawartość: 18 osobnych dynamicznych frameworków: Mpv 0.36.0, FFmpeg 6.0 (Avcodec, Avformat,
  Avfilter, Avutil, Swresample, Swscale), Ass 0.17.1, Freetype 2.13.2, Harfbuzz 8.1.1, Fribidi
  1.0.13, Mbedtls/Mbedcrypto/Mbedx509 3.4.1 (Apache-2.0), Dav1d 1.2.1, Xml2 2.11.5, Uchardet 0.0.8
  (MPL-1.1/GPL-2+/LGPL-2.1+), Png16. Ładowane przez `DynamicLibrary.open('Mpv.framework/Mpv')`
  (`media_kit-1.2.6/lib/src/player/native/core/native_library.dart`).

### Windows

- Źródło: `media_kit_libs_windows_video-1.0.11/windows/CMakeLists.txt` pobiera
  `mpv-dev-x86_64-20230924-git-652a1dd.7z` (MD5 `a832ef24…`) z wydania `2023-09-24` repozytorium
  `github.com/media-kit/libmpv-win32-video-build` (commit `1bcaec85`): mpv `652a1dd`, FFmpeg n6.0.
- Zawartość: jeden `libmpv-2.dll` ze statycznie wkompilowanymi FFmpeg (LGPL-3.0+), libass,
  freetype, harfbuzz, fribidi 1.0.13, mbedtls (Apache-2.0), dav1d, libxml2, libjxl (BSD-3), lcms2
  (MIT), uchardet, mujs (ISC), libarchive, SPIRV-Cross (Apache-2.0), shaderc, zimg, soxr, speex,
  bs2b, webp, mysofa, libvpl.
- **Przepis budowania** (ustalony 2026-12-26): `github.com/media-kit/libmpv-win32-video-cmake`,
  commit `af821697a4d779bd6a09f9a5cf2fb6418d7ca2fd` z 2023-09-24 06:06 UTC (wydanie: 07:51 UTC).
  Commit nie należy już do żadnej gałęzi, wskazuje go dziennik aktywności repozytorium. 238 opcji
  FFmpeg zapisanych w DLL jest w tej samej kolejności co w przepisie, opcje mpv też się zgadzają:
  mpv `-Dgpl=false`, FFmpeg `--disable-gpl --disable-nonfree --enable-version3`. Całość: LGPL-3.0+.
- **LZO (GPL):** przepis buduje libarchive z `--with-lzo2`, ale w symbolach z tego samego wydania
  (`mpv-debug-…7z`) i w napisach DLL kodu LZO nie ma: mpv nie włącza filtra lzop. Nie ma też x264,
  x265, xvidcore, rubberband ani libpostproc.
- **Źródła i teksty licencji:** archiwum `flutchat-libmpv-windows-sources.tar` przy wydaniach
  `v0.1.0-beta.7` i `v0.1.0-beta.8` (przepis, łatki, źródła składników); musi być dostępne tak długo,
  jak paczki z tą biblioteką. Wersje bibliotek branych z gałęzi głównej ustalono po dacie; dla libass
  i dav1d metoda daje commity zapisane w DLL. Składniki i teksty:
  `assets/licenses/LICENSE-libmpv-Windows.txt`. Paczka `v0.1.0-beta.7` tych tekstów nie miała.
- Ten sam pakiet pobiera `ANGLE.7z` v1.0.1 z `github.com/alexmercerind/flutter-windows-ANGLE-OpenGL-ES`
  (`d3dcompiler_47.dll` Microsoftu, `vk_swiftshader.dll`, `vulkan-1.dll`, `zlib.dll`), bez pliku
  licencji; pochodzenia nie sprawdziłem. Teksty licencji ANGLE, SwiftShader i Vulkan są na ekranie
  „O programie” (dołącza je Flutter). `zlib.dll` nie trafia do paczki.
- Na komputerach media_kit pozwala podmienić bibliotekę zmienną `LIBMPV_LIBRARY_PATH`.

### Linux

`media_kit_video-2.0.1/linux/CMakeLists.txt` szuka systemowego mpv przez `pkg_check_modules`,
lista dołączanych bibliotek jest pusta; libmpv ładuje się z systemu w czasie działania. mimalloc
2.1.2 (MIT) pobierany przez pakiet libs nie jest używany. Zbudowana paczka linkuje dynamicznie
`libmpv.so.2`, `libwebkit2gtk-4.1.so.0`, `libsoup-3.0.so.0`, `libsecret-1.so.0`, `libgtk-3.so.0`
(sprawdzone `ldd` na czystym klonie).

## Źródła licencji

- mpv `Copyright` (v0.36.0): domyślnie GPLv2+, z `-Dgpl=false` LGPLv2.1+ (bez części GPL).
- FFmpeg `LICENSE.md` (n6.0): domyślnie LGPL-2.1+; `--enable-version3` podnosi do LGPL-3.0+ i jest
  wymagane przy mbedTLS (Apache-2.0); `--enable-gpl` zrobiłby z całości GPL.
- Teksty: LGPL-3.0 (§4 „Combined Works”), GPL-3.0 (§6, §10), LGPL-2.1 (§6, §10), Apache-2.0 (§4).

## Obowiązki przy rozpowszechnianiu (opis, nie interpretacja prawna)

Dla bibliotek na LGPL-3.0 (FFmpeg) i LGPL-2.1 (mpv, fribidi) w paczkach Android, Apple i Windows:

1. **Informacja i teksty licencji** (LGPL-3 §4a–b): zaznaczyć, że biblioteka jest użyta i na jakiej
   licencji, dołączyć teksty GPL-3.0 i LGPL-3.0 (i LGPL-2.1). Jeśli aplikacja pokazuje informacje o
   prawach autorskich (ekran „O programie”), dodać tam też tę informację (§4c).
2. **Możliwość podmiany biblioteki** (§4d): albo przekazać kod źródłowy biblioteki i pliki
   pozwalające połączyć aplikację z jej zmienioną wersją (§4d0), albo użyć mechanizmu biblioteki
   współdzielonej, który pozwala podmienić bibliotekę (§4d1). `libmpv.so` na Androidzie i
   frameworki Apple są osobnymi bibliotekami dynamicznymi, DLL na Windows też.
3. **Źródła** odpowiadające binariom (GPL-3 §6, przez LGPL-3 §4d0/§4e): np. odnośnik do
   konkretnego wydania i commitu repozytoriów wyżej (§6d dopuszcza „równoważny dostęp” obok
   pobierania), na co najmniej tak długo, jak dostępne są binaria.
4. **Informacje instalacyjne** (LGPL-3 §4e, GPL-3 §6 „User Product”): dla urządzeń konsumenckich
   (telefony) — informacje potrzebne, żeby zainstalować zmienioną wersję biblioteki. Na iOS
   biblioteka jest w podpisanej paczce aplikacji; czy i jak da się to spełnić, to **pytanie
   prawne**, na które ta notatka nie odpowiada.
5. **Bez dodatkowych ograniczeń** (LGPL-2.1 §10, GPL-3 §10): warunki rozpowszechniania nie mogą
   zabraniać zmian ani inżynierii wstecznej potrzebnej do debugowania takich zmian. Znany spór
   dotyczy warunków App Store.
6. **Apache-2.0 §4** (mbedtls, SPIRV-Cross, BoringSSL): dołączyć tekst licencji i ewentualne pliki
   `NOTICE`, oznaczyć zmienione pliki.
7. **FreeType License**: wzmianka o użyciu FreeType w dokumentacji.

Spełnienie w programie: punkty 1, 3, 6 i 7 obejmują pliki `assets/licenses/LICENSE-libmpv-FFmpeg.txt` i `LICENSE-libmpv-Windows.txt`
(ekran „O programie”): teksty LGPL-2.1, LGPL-3.0, GPL-3.0, Apache-2.0 i licencji składników oraz
odnośniki do wydań ze źródłami. Paczki dla macOS i iOS nie są jeszcze wydawane.

Na Linuksie paczka nie zawiera tych bibliotek; obowiązki ma dystrybucja, która je rozprowadza
(dla formatów z dołączonymi bibliotekami, np. AppImage albo Flatpak, sprawa wraca).

## BoringSSL w webcrypto

- `webcrypto` 0.6.4 (Apache-2.0) sam nie zawiera BoringSSL; zależy od pakietu `boring` 0.6.0
  (BSD-3, `pubspec.lock`).
- `boring-0.6.0/tool/REVISION`: commit BoringSSL `3ee9d4fa365890a2d180ee809764895c8e4f007f`
  (2026-12-05).
- BoringSSL zmienił licencję na Apache-2.0 commitem `33d1049b1f73` z 2025-02-03 („Switch the
  license to Apache 2.0, matching OpenSSL upstream”); użyta rewizja jest 1978 commitów później.
- `boring-0.6.0/third_party/boringssl/LICENSE` jest identyczny z plikiem w BoringSSL (blob
  `37a5b743`): Apache-2.0 plus uwaga o licencji Go dla kodu testów, który się nie kompiluje. Brak
  warunków OpenSSL/SSLeay (z klauzulą reklamową), o które martwił się raport f32.
- Domyślny tryb budowania `fetch` pobiera gotowe `libbssl_dart` z wydania
  `boring-binaries-20261207-9b4c7d98b082` repozytorium `dart-lang/tools`, sumy SHA-256 w
  `boring-0.6.0/lib/src/hook_helpers/hashes.dart`. Aplikacja nie zmienia tego trybu.
- Apache-2.0 jest zgodna z GPL-3.0, ale nie z GPL-2.0-only (lista FSF).

## Jak wypadają licencje dla tego projektu (porównanie, nie rekomendacja)

| | MIT | Apache-2.0 | MPL-2.0 | GPL-3.0 |
|---|---|---|---|---|
| Rodzaj | zezwalająca | zezwalająca z patentami | słaby copyleft na poziomie pliku | silny copyleft |
| Łączenie z LGPL (libmpv/FFmpeg) w paczce | tak; obowiązki LGPL i tak trzeba spełnić | tak; jw. | tak; jw. | tak; całość na GPL-3.0, LGPL-3.0 jest z nią zgodna |
| Zgodność z Apache-2.0 (BoringSSL, mbedtls) | tak | tak | tak | tak (GPL-3.0, nie GPL-2.0) |
| Zgodność z MPL-2.0 (`dbus`, `nm`) | tak, pliki MPL zostają na MPL | jw. | tak | tak (MPL-2.0 dopuszcza GPL, o ile pliki nie mają „Incompatible With Secondary Licenses”) |
| Forki zamknięte (np. firmowe wersje) | dozwolone | dozwolone | dozwolone, ale zmiany w plikach projektu muszą być jawne | niedozwolone przy rozpowszechnianiu: źródła całości |
| Patenty | brak wyraźnej licencji | wyraźna licencja i jej utrata przy pozwie | wyraźna licencja | wyraźna licencja |
| App Store (iOS/macOS) | bez przeszkód ze strony licencji projektu | jw. | zwykle bez przeszkód | znany konflikt GPL §10 z warunkami sklepu (sprawa VLC 2011) |
| Google Play, F-Droid, Flathub | bez przeszkód | bez przeszkód | bez przeszkód | bez przeszkód; F-Droid preferuje wolne licencje (każda z czterech się kwalifikuje) |
| Obowiązki dla rozpowszechniających binaria | informacja o licencji | informacja, NOTICE, oznaczenie zmian | źródła plików MPL | pełne źródła i informacje instalacyjne |
| Przyjmowanie wkładu | prosto | prosto (wkład na tej samej licencji, §5) | prosto | prosto; zmiana licencji później wymaga zgody autorów |

Niezależnie od wyboru licencji projektu obowiązki z LGPL dla gotowych libmpv/FFmpeg (punkty 1–7
wyżej) zostają, bo dotyczą tych bibliotek, nie kodu flutchat.

## PDFium w podglądzie PDF (MED-14, f47)

- Pakiety: `pdfrx` 3.8.2 (MIT), `pdfrx_engine` 0.10.9, `pdfium_flutter` 0.4.4, `pdfium_dart` 0.4.5
  (`pubspec.lock`).
- Android, Linux, Windows: hook natywnych zasobów `pdfium_dart-0.4.5/hook/build.dart` pobiera
  gotowe biblioteki z wydania chromium/8125 `bblanchon/pdfium-binaries` (sumy SHA-256 wpisane
  w hooku) i kompiluje małą bibliotekę `pdfrx_pdfium_gate` (kod pakietu, MIT). iOS i macOS:
  podspec `pdfium_flutter-0.4.4/darwin/` pobiera xcframework `espresso3389/pdfium-xcframework`.
  Web: `pdfium.wasm` z zasobów pakietu pdfrx (bez CDN).
- Wydanie zbudowano z `pdf_enable_v8 = false` i `pdf_enable_xfa = false` (`args.gn` w
  archiwum): bez silnika JavaScriptu i formularzy XFA.
- Wkompilowane składniki i ich licencje: PDFium (BSD-3-Clause), pdfium-binaries (MIT), Abseil
  (Apache-2.0), AGG (BSD-3), Dragonbox (Apache-2.0 z wyjątkiem LLVM / BSL-1.0), fast_float
  (MIT/Apache-2.0/BSL-1.0), FreeType (FTL), HarfBuzz (MIT), Highway (Apache-2.0), ICU
  (Unicode-3.0), Little CMS (MIT), libjpeg-turbo (IJG, BSD-3, Zlib), OpenJPEG (BSD-2), libpng
  (libpng-2.0), LLVM libc (Apache-2.0 z wyjątkiem LLVM), simdutf (MIT/Apache-2.0), zlib (Zlib);
  na Androidzie dodatkowo Catapult (BSD-3), cpu_features (Apache-2.0) i libunwind (Apache-2.0
  z wyjątkiem LLVM).
- Hook odrzuca katalog `licenses/` z archiwum, a pakiety nie rejestrują licencji w
  `LicenseRegistry`. Teksty zebrałem z archiwów (sprawdzonych sumą) do
  `assets/licenses/LICENSE-PDFium.txt`; wpis „PDFium” w `lib/src/about/bundled_resources.dart`
  pokazuje je na ekranie „O programie”.
- Żaden składnik nie jest na GPL ani LGPL.

## Czego nie sprawdzono

- Pochodzenie plików w `ANGLE.7z`.
- Licencja `libmediakitandroidhelper.so`.
- Zawartość gotowego `libbssl_dart` (czy zbudowano go dokładnie z rewizji z `REVISION`).
- Prawna ocena iOS (biblioteki LGPL w podpisanej paczce) — pytanie do prawnika.
- `assets/badge/*.ico` (pochodzenie, raport f32) — poza bibliotekami natywnymi.
- Licencje w xcframework PDFium dla iOS i macOS (tekstów nie porównałem z archiwami Linux i
  Android; wydanie to samo, chromium/8125) i czy ta budowa też jest bez V8.
