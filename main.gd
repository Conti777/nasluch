extends Control
## NASLUCH - prototyp 0.14 (przechwycone wiadomosci od 6 nadawcow, Dziennik operatora)
## Nowe: wygodniejsze strojenie (przyspieszenie klawiszy, AFC, skaner),
## pasmo glebokie z nowymi typami sygnalow, kolejne automaty, fragmenty 9-16.

enum State { TITLE, SHIFT, STATION, NIGHT, ENDING, LOG }   # SHIFT = przy konsoli, STATION = dzien (zakupy), NIGHT = przekroj stacji
const Station := preload("res://station.gd")
const NIGHT_SLACK := 50.0         # o ile noc jest dluzsza niz czas nasluchu (s)
const ST_POS := Vector2(340, 100) # polozenie przekroju na ekranie nocy
const MINI_POS := Vector2(1040, 570)
const MINI_K := 0.25
const FONT_PATH := "res://fonts/VT323-Regular.ttf"
const FONT_SCALE := 1.3           # VT323 jest drobna: wszystkie rozmiary tekstu mnozone przez to
enum Ev { NONE, STORM, WINDOW }

# --- Strojenie balansu: zmieniaj smialo ---
const SHIFT_TIME := 75.0          # bazowa dlugosc zmiany (s)
const LOCK_THRESHOLD := 0.3       # minimalna sila sygnalu, zeby dekodowac
const KEY_TUNE_MIN := 0.02        # strojenie klawiszami: predkosc na starcie (pasmo/s)
const KEY_TUNE_MAX := 0.38        # ...i po rozpedzeniu
const KEY_TUNE_RAMP := 0.7        # ile sekund trwa rozpedzanie
const KEY_TUNE_SLOW := 0.008      # z wcisnietym Shift
const WHEEL_STEP := 0.0015        # jeden zabek kolka myszy
const COMBO_WINDOW := 5.0         # ile sekund trwa seria po dekodowaniu
const COMBO_STEP := 0.1           # +10% za kazdy sygnal w serii (maks. 10)
const AUTO_RATE := 0.25           # szybkosc automatu na poziom
const ANOMALY_FROM_SHIFT := 2
const EVENTS_FROM_SHIFT := 4
const EVENT_TIME := 12.0
const ANOMALY_LIFE := 25.0
const DEEP_MULT := 2.0            # mnoznik danych w pasmie glebokim
const AFC_RATE: Array[float] = [0.0, 0.006, 0.012, 0.02]   # jak szybko AFC goni sygnal
const SCAN_CD: Array[float] = [0.0, 4.0, 2.5, 1.0]          # odnowienie skanera (s)
const ENC_TIME := 10.0            # spotkanie: ile sekund masz na dostrojenie
const ENC_NEED := 2.0             # ile sekund trzeba utrzymac strojenie
const ENC_WIDTH := 0.08           # szerokosc okna strojenia podrecznego odbiornika
const ENC_KEY_SPEED := 0.7        # predkosc strojenia klawiszami podczas spotkania
const ENC_MOUSE_SPEED := 0.9      # predkosc, z jaka wskaznik goni kursor myszy
const ENC_BASE_SPEED := 0.4       # jak szybko plywa sygnal obecnosci
const ENC_SPEED_PER_FRAG := 0.028 # ...i o ile przyspiesza z kazdym fragmentem
const ENC_MAX_SPEED := 0.9
const ENC_HOLD_SLOW := 0.6        # zlapany sygnal zwalnia: czuc, ze go trzymasz
const ENC2_CHASE := 0.3           # spotkanie "Cisza": predkosc, z jaka sygnal goni wskaznik
const ENC2_CHASE_PER_FRAG := 0.012
const ENC2_LUNGE := 1.6           # predkosc skoku
const ENC2_LUNGE_TIME := 0.35     # ile trwa skok
const ENC2_WARN := 0.45           # ile wczesniej sygnal ostrzega (robi sie zolty)
const ENC2_CAUGHT := 1.2          # ile sekund namierzenia konczy sie przegrana
const ENC_PANEL := Rect2(340, 640, 600, 50)
const DEEP_FRAGS := 16           # fragmenty 9-16: pasmo glebokie, 17-24: martwe
const DEAD_MULT := 3.0            # mnoznik danych w martwym pasmie
const BAIT_COUNT := 3             # ile przynet naraz na martwym pasmie
const LOC_PERIOD := 6.0           # Lokator: co ile sekund przebiega po pasmie
const ENC3_TIME := 12.0           # spotkanie "Zamiana"
const ENC3_NEED := 2.0            # ile trzymac prawdziwy sygnal
const ENC3_FAKE := 0.9            # ile trzymania falszywego konczy sie przegrana
const ENC3_SPEED := 0.35
const HB_PERIOD := 1.15           # rytm serca (s)
const RELIEF_ARRIVE := 12.0       # ostatnia noc: po ilu sekundach zmiennik puka
const RELIEF_KNOCK := 60.0        # jak dlugo puka, zanim wejdzie sam
const RELIEF_STEP := 6.0          # ile idzie od drzwi do radia
const SHALLOW_FRAGS := 8          # fragmenty 1-8: pasmo krotkie, 9-16: glebokie

const U_ANT := 0
const U_DEC := 1
const U_CH := 2
const U_AMP := 3
const U_AUTO := 4
const U_TIME := 5
const U_NIGHT := 6
const U_ANOM := 7
const U_AFC := 8
const U_SCAN := 9
const U_AUTO2 := 10
const U_DEEP := 11
# rozdzial II (druga strona sklepu, wymaga pasma glebokiego)
const U_HYDRO := 12
const U_TRACK := 13
const U_SHIELD := 14
const U_LOCKS := 15
const U_LIGHTS := 16
const U_TX := 17
# rozdzial III (ta sama strona sklepu, wymaga Nadajnika)
const U_PHONES := 18
const U_BAITDET := 19
const U_LOCATOR := 20
const SHOP_PAGE_SIZE := 12

# --- glos: krotkie nagrania sklejane w komunikaty i przepuszczane przez filtr radiowy
const VOICE_DIR := "res://audio/glos/klipy/"
const VOICE_FILES := {
	"0": "01_zero", "1": "02_jeden", "2": "03_dwa", "3": "04_trzy", "4": "05_cztery",
	"5": "06_piec", "6": "07_szesc", "7": "08_siedem", "8": "09_osiem", "9": "10_dziewiec",
	"uwaga": "11_uwaga", "powtarzam": "12_powtarzam", "koniec": "13_koniec", "grupa": "14_grupa",
	"k7": "15_k_siedem", "operator": "16_operator", "nie_odpowiadaj": "17_nie_odpowiadaj", "sluchamy": "18_sluchamy",
}
const VOICE_WORD_GAP := 0.14      # przerwa miedzy slowami (s)
const VOICE_PAUSE := 0.45         # "_" w komunikacie
const VOICE_LONG := 1.6           # "__" w komunikacie
const VOICE_GAIN := 1.25          # glosnosc glosu wzgledem tonow
const RADIO_HP := 380.0           # filtr radiowy: obciecie basow (Hz)
const RADIO_LP_TUNED := 3000.0    # ...i gory, gdy dostrojone
const RADIO_LP_OFF := 750.0       # ...gdy rozstrojone: glos zduszony
const RADIO_DRIVE := 2.4          # przesterowanie

# --- muzyka: petle na osobnej szynie "Muzyka" z filtrem dolnoprzepustowym
const MUSIC := {
	"tytul": "res://audio/petle/tytul.ogg",
	"r1": "res://audio/petle/rozdzial1.ogg",
	"r2": "res://audio/petle/rozdzial2.ogg",
	"r3": "res://audio/petle/rozdzial3.ogg",
}
const CodeMusic := preload("res://music.gd")
const MUSIC_CODE_TRACKS := ["tytul", "r1", "r2", "r3"]   # te utwory moga grac z kodu zamiast z pliku
const MUSIC_CODE_MODE := {"tytul": 0, "r1": 1, "r2": 2, "r3": 3}
const MUSIC_XFADE := 2.5          # przejscie miedzy utworami (s)
const MUSIC_DB_MENU := -8.0       # glosnosc na ekranie tytulowym i w dzien
const MUSIC_DB_STATION := -13.0   # w widoku stacji
const MUSIC_DB_CONSOLE := -19.0   # przy konsoli: radio jest wazniejsze

# "shift": po ktorej zmianie sie odblokowuje, "frag": ile fragmentow trzeba miec
const UPS: Array[Dictionary] = [
	{"name": "Antena kierunkowa", "desc": "szersze okno strojenia", "base": 30, "growth": 1.6, "max": 8, "shift": 0, "frag": 0},
	{"name": "Szybszy dekoder", "desc": "krótsze dekodowanie", "base": 40, "growth": 1.6, "max": 8, "shift": 0, "frag": 0},
	{"name": "Dodatkowy kanał", "desc": "więcej sygnałów naraz", "base": 60, "growth": 1.7, "max": 5, "shift": 0, "frag": 0},
	{"name": "Wzmacniacz", "desc": "+20% danych", "base": 80, "growth": 1.7, "max": 20, "shift": 2, "frag": 0},
	{"name": "Automat dekodujący", "desc": "sam dekoduje zwykłe sygnały", "base": 120, "growth": 1.8, "max": 6, "shift": 3, "frag": 0},
	{"name": "Dłuższa zmiana", "desc": "+10 s nasłuchu", "base": 100, "growth": 1.9, "max": 4, "shift": 4, "frag": 0},
	{"name": "Pasmo nocne", "desc": "+50% danych, więcej rzadkich", "base": 500, "growth": 1.0, "max": 1, "shift": 6, "frag": 0},
	{"name": "Analizator anomalii", "desc": "anomalia wyraźniejsza", "base": 150, "growth": 1.8, "max": 3, "shift": 0, "frag": 1},
	{"name": "AFC", "desc": "wskaźnik sam trzyma sygnał", "base": 400, "growth": 2.0, "max": 3, "shift": 7, "frag": 0},
	{"name": "Skaner [Spacja]", "desc": "skok do najbliższego sygnału", "base": 600, "growth": 2.2, "max": 3, "shift": 9, "frag": 0},
	{"name": "Kolejny automat", "desc": "dodatkowy automat", "base": 2500, "growth": 3.0, "max": 2, "shift": 11, "frag": 0},
	{"name": "Pasmo głębokie", "desc": "nowe sygnały, dane x2", "base": 3000, "growth": 1.0, "max": 1, "shift": 0, "frag": 8},
	# "req": indeks ulepszenia, ktore trzeba miec
	{"name": "Hydrofon", "desc": "impuls trwa 3 s dłużej", "base": 8000, "growth": 2.2, "max": 3, "shift": 0, "frag": 0, "req": 11},
	{"name": "Namiernik skoków", "desc": "widać, dokąd skoczy przekaz", "base": 15000, "growth": 1.0, "max": 1, "shift": 0, "frag": 0, "req": 11},
	{"name": "Ekranowanie konsoli", "desc": "obecność niszczy mniej danych", "base": 12000, "growth": 2.5, "max": 2, "shift": 0, "frag": 0, "req": 11},
	{"name": "Zamki w drzwiach", "desc": "obecność idzie wolniej", "base": 10000, "growth": 2.2, "max": 3, "shift": 0, "frag": 0, "req": 11},
	{"name": "Lampy awaryjne", "desc": "szybciej chodzisz po stacji", "base": 9000, "growth": 2.2, "max": 3, "shift": 0, "frag": 0, "req": 11},
	{"name": "Nadajnik", "desc": "odpowiedz im (koniec rozdziału)", "base": 250000, "growth": 1.0, "max": 1, "shift": 0, "frag": 16, "req": 11},
	{"name": "Słuchawki", "desc": "prawdziwe sygnały słychać z dalej", "base": 12000, "growth": 1.8, "max": 3, "shift": 0, "frag": 0, "req": 17},
	{"name": "Wykrywacz przynęt", "desc": "przynęty migoczą na widmie", "base": 20000, "growth": 1.8, "max": 2, "shift": 0, "frag": 0, "req": 17},
	{"name": "Lokator", "desc": "co kilka sekund widać, gdzie coś nadaje", "base": 35000, "growth": 1.0, "max": 1, "shift": 0, "frag": 0, "req": 17},
]

const COMMON: Array[String] = ["boja meteorologiczna", "radiolatarnia", "kuter rybacki", "telemetria satelity", "krótkofalowiec", "prognoza dla żeglugi"]
const RARE: Array[String] = ["stacja numeryczna", "nieznane źródło", "transmisja szyfrowana"]
const DEAD_COMMON: Array[String] = ["nośna bez treści", "oddech", "echo stacji", "stary sygnał wywoławczy", "pusty kanał", "czyjeś kroki"]
const DEAD_RARE: Array[String] = ["stacja numeryczna", "twój głos", "lista nazwisk"]
const DEEP_COMMON: Array[String] = ["wzorzec czasu", "sonar pasywny", "kabel podmorski", "okręt podwodny", "sejsmograf", "latarnia głębinowa"]
const DEEP_RARE: Array[String] = ["rozkaz szyfrowany", "głos spod lodu", "sygnał bez nadawcy"]

# straszaki: im wiecej fragmentow i nocy, tym czesciej interfejs klamie
const SCARE_FROM_NIGHT := 3
const SCARE_GAP_MIN := 16.0
const SCARE_GAP_MAX := 34.0
const GHOST_LINES: Array[String] = [
	"wiemy, że tam siedzisz.",
	"nie odwracaj się.",
	"ktoś zapalił światło w korytarzu.",
	"policz sygnały jeszcze raz.",
	"twoja zmiana już się kiedyś skończyła.",
	"słyszymy, jak oddychasz.",
	"zostaw to. idź spać.",
	"on też patrzył w miniaturę.",
]
const READOUT_WORDS: Array[String] = ["SŁUCHAMY", "JESTEŚ SAM?", "NIE STRÓJ", "K-7"]
const ROOM_WORDS: Array[String] = ["WYŻEJ", "NIE ŚPIJ", "SŁUCHAMY", "POLICZ", "OTWARTE", "GŁĘBIEJ"]

# szepty: nagroda za udane spotkanie, po kolei
const WHISPERS: Array[String] = [
	"Dobrze słuchasz.",
	"Nie jesteśmy w pokoju. Jesteśmy w odbiorniku.",
	"To nie my gasimy generator.",
	"Policz stopnie do piwnicy. Jest o jeden więcej niż wczoraj.",
	"On też próbował nas wyciszyć.",
	"Słyszeliśmy, jak śpisz.",
	"Ktoś stroi się do ciebie od drugiej strony.",
	"Zostaw drzwi otwarte.",
	"Twoja zmiana skończy się wcześniej, niż myślisz.",
	"Jeszcze kilka nocy.",
]

# %d w fragmencie = numer biezacej zmiany
const FRAGMENTS: Array[String] = [
	"...powtarzam. Stacja K-7 nie nadaje od jedenastu lat. Jeśli to słyszysz, nie odpowiadaj.",
	"Liczyliśmy boje trzy razy. Zawsze wychodzi o jedną za dużo.",
	"Operator przed tobą też zapisywał częstotliwości. Sprawdź szufladę pod konsolą.",
	"To nie jest zakłócenie. Zakłócenia nie uczą się twojego rytmu strojenia.",
	"Słyszymy, kiedy poprawiasz antenę. Dziękujemy. Teraz jest nam bliżej.",
	"Nie patrz w okno podczas dekodowania. Powtarzam: nie patrz w okno.",
	"Zmiana numer %d. Operator sam. Światło w stacji zapalone. Potwierdzam.",
	"Koniec nasłuchu. Teraz my słuchamy ciebie.",
	"Zszedłeś niżej. Dobrze. Na tych częstotliwościach woda niesie głos przez pół świata.",
	"Stacja K-7 nie zamilkła. Stacja K-7 zeszła pod wodę razem z nami.",
	"W szufladzie był zeszyt, prawda? Ostatnia strona jest zapisana twoim charakterem pisma.",
	"Automaty dekodują to, na co im pozwalamy. Resztę zostawiamy dla ciebie.",
	"Policz anteny na dachu. Potem policz jeszcze raz, po zmroku.",
	"Zmiana numer %d trwa dłużej, niż pokazuje zegar. Sprawdź datę.",
	"Nie nadajemy do stacji. Nadajemy do operatora. Zawsze do operatora.",
	"Dziękujemy za nasłuch. Zmiennik już idzie. Zostaw dla niego włączone światło.",
	"Słyszysz tę ciszę? To nie pustka. To my, wszyscy naraz, czekamy, aż przestaniesz kręcić gałką.",
	"Każdy z nas zbudował nadajnik. Każdy chciał odpowiedzieć. Odpowiedź zawsze brzmi tak samo.",
	"Taśmy w K-7 są ponumerowane. Ostatnia jest podpisana. Nie twoim pismem. Jeszcze nie.",
	"Stacja numeryczna nie czyta szyfru. Czyta daty zmian. Twoja jest na końcu listy.",
	"Noc numer %d. Operator nie jest sam. Operator nigdy nie był sam.",
	"Zmiennik wyszedł już z miasta. W kieszeni ma zeszyt z twoim imieniem na marginesie.",
	"Możesz zostawić światło. Możesz je zgasić. Jedno i drugie jest odpowiedzią.",
	"Słyszymy go na drodze. Zdecyduj, zanim zapuka.",
]

# przechwycone wiadomosci: nadawcy i ich historie. "band" = od ktorego pasma moze przyjsc wiadomosc,
# kolejna wiadomosc nadawcy pojawia sie najwczesniej "gap" nocy po poprzedniej (liczac od "start")
const SENDERS: Array[Dictionary] = [
	{"id": "mewa", "name": "Kuter Mewa", "start": 2, "gap": 2, "msgs": [
		[0, "Tu Mewa, Mewa. Sieci puste trzeci dzień. Wracamy jutro."],
		[0, "Tu Mewa. Nie wróciliśmy. Mgła taka, że nie widać dziobu."],
		[0, "Widzimy światło na wodzie, na północ od nas. Tam nie ma latarni."],
		[0, "Światło jest bliżej. Bosman mówi, że słyszy w nim radio."],
		[0, "Płyniemy do światła. Jeśli ktoś to słyszy, powiedzcie żonie Antka, że..."],
		[1, "Tu Mewa. Jest ciepło. Nie szukajcie nas."]],
		"voice": ["mewa_tu", "_", "mewa_sieci", "__", "mewa_swiatlo", "__"]},
	{"id": "boja", "name": "Boja meteo nr 4", "start": 3, "gap": 3, "msgs": [
		[0, "BOJA 4. Wiatr 12 węzłów. Fala 1,5 m. Woda 6 stopni."],
		[0, "BOJA 4. Wiatr 0 węzłów. Fala 0 m. Woda 6 stopni. Brak ruchu powierzchni."],
		[0, "BOJA 4. Głębokość czujnika: 40 m. Czujnik zamontowany na powierzchni."],
		[1, "BOJA 4. Głębokość czujnika: 400 m. Woda minus 2 stopnie. Stukanie w kadłub."],
		[1, "BOJA 4. BOJA 4. BOJA 4. BOJA 5. BOJA 6. BOJA 7."]],
		"voice": ["boja_cztery", "_", "boja_wiatr", "1", "2", "_", "boja_woda", "6", "boja_stopni", "__"]},
	{"id": "heniek", "name": "Krótkofalowiec SP9", "start": 4, "gap": 3, "msgs": [
		[0, "SP9, Heniek z miasta. Słyszę stację numeryczną na nieużywanej częstotliwości. Ktoś jeszcze?"],
		[0, "Nagrałem ją. Czyta cyfry, ale głos jest jakiś znajomy."],
		[1, "Sprawdziłem w urzędzie. Stacja K-7 jest wyłączona od jedenastu lat. Kto tam siedzi?"],
		[1, "Pojadę tam w weekend. Mapa pokazuje jedną drogę i jeden budynek."],
		[2, "Stoję przed stacją. W oknie pali się światło. Nikt nie otwiera."]],
		"voice": ["heniek_halo", "_", "heniek_sp9", "__", "heniek_slysze", "__"]},
	{"id": "latarnik", "name": "Latarnia Ostra", "start": 8, "gap": 2, "msgs": [
		[1, "Latarnia Ostra. Światło sprawne. Statków brak od tygodnia."],
		[1, "Latarnia Ostra. Ktoś puka w drzwi od strony morza. Od strony morza są tylko skały."],
		[1, "Zgasiłem światło. Pukanie ustało. Statki nie przypływają, ale coś innego tak."],
		[1, "Latarnia Ostra. Zapaliłem znowu. Przepraszam. Musiałem coś zobaczyć."]],
		"voice": ["latarnik_ostra", "_", "latarnik_puka", "__"]},
	{"id": "okret", "name": "Okręt 31", "start": 10, "gap": 2, "msgs": [
		[1, "Okręt 31 do bazy. Głębokość dwieście. Słyszymy sygnał z dna, rytm równy jak serce."],
		[1, "Okręt 31. Sygnał wywołuje nas po nazwisku. Wszystkich po kolei."],
		[1, "Okręt 31. Kapitan kazał odpowiedzieć. Nadajnik grzeje się sam."],
		[1, "Tu okręt trzydzieści jeden. Nie, tu K-7. Nie, tu..."]],
		"voice": ["okret_baza", "_", "okret_sygnal", "__", "okret_nazwisko", "__"]},
	{"id": "lista", "name": "Lista zmian", "start": 1, "gap": 1, "msgs": [
		[2, "Zmiana pierwsza: Wolski. Zostawił światło."],
		[2, "Zmiana siódma: Mateja. Zostawił światło."],
		[2, "Zmiana jedenasta: nazwisko zamazane od środka taśmy."],
		[2, "Zmiana dwunasta: ty."],
		[2, "Zmiana trzynasta: Sobczak, krótkofalowiec z miasta. Przyjedzie w weekend."]],
		"voice": ["stacja_zmiana", "1", "_", "stacja_zmiana", "7", "__"]},
]

# nowe nagrania glosu (audio/glos/nowe_klipy): podpinaja sie same, gdy sa w projekcie
const VOICE_EXTRA_DIR := "res://audio/glos/nowe_klipy/"
const VOICE_EXTRA: Array[String] = [
	"stacja_tu", "stacja_odbior", "stacja_potwierdzam", "stacja_brak", "stacja_nastepna", "stacja_zmiana",
	"mewa_tu", "mewa_sieci", "mewa_swiatlo", "mewa_plyniemy", "mewa_cieplo",
	"boja_cztery", "boja_wiatr", "boja_fala", "boja_woda", "boja_glebokosc", "boja_stopni", "boja_metrow",
	"heniek_halo", "heniek_sp9", "heniek_slysze", "heniek_jade",
	"latarnik_ostra", "latarnik_puka", "latarnik_zgasilem", "latarnik_przepraszam",
	"okret_baza", "okret_sygnal", "okret_nazwisko", "okret_k7",
	"obecnosc_blisko", "obecnosc_niesam", "obecnosc_dziekujemy", "obecnosc_swiatlo", "obecnosc_slyszymy",
]

const STATION_NOTES := {
	"drawer": "Zeszyt poprzedniego operatora. Częstotliwości, daty i twoje imię na marginesie.",
	"shelves": "Taśmy z nasłuchu w magazynie. Ostatnia jest opisana jutrzejszą datą.",
	"window": "Za oknem ciemno. W szybie odbija się pokój. I ktoś, kto stoi za tobą.",
	"count": "Trzy anteny zamontowałeś sam. Na maszcie są cztery.",
}

# taśmy w K-7: jedna na noc
const TAPES: Array[String] = [
	"Taśma 1. Operator czyta numery stacji K-7. Głos spokojny. Za spokojny.",
	"Taśma 2. Operator mówi, że ktoś przestawia krzesło przy konsoli. Śmieje się. Potem przestaje.",
	"Taśma 3. Operator nic nie mówi. Słychać, jak liczy anteny na dachu. Doliczył do pięciu.",
	"Taśma 4. Operator buduje nadajnik. Pyta, czy ktoś go słyszy. Ktoś odpowiada.",
	"Taśma 5. Operator zostawia światło. Kroki na schodach. Koniec nagrania.",
	"Taśma 6. Na pudełku jest twoje imię. Na taśmie ktoś czyta cyfry. To twój głos.",
]

const ENDING_A: Array[String] = [
	"Zostawiasz światło.",
	"Zmiennik wchodzi, otrzepuje śnieg z kurtki i siada do konsoli.",
	"Pierwsza noc. Na paśmie, bardzo cicho, ktoś czyta cyfry.",
	"Zna ten głos. Jeszcze nie wie skąd.",
]
const ENDING_A_LATE: Array[String] = [
	"Nie zdecydowałeś. Zmiennik i tak wszedł.",
	"Mija cię w korytarzu, jakby cię nie było, i siada do konsoli.",
	"Pierwsza noc. Na paśmie, bardzo cicho, ktoś czyta cyfry.",
	"Zna ten głos. Jeszcze nie wie skąd.",
]
const ENDING_B: Array[String] = [
	"Wyrywasz kable z nadajnika. Światło w stacji gaśnie.",
	"Zmiennik puka jeszcze trzy razy. Potem kroki oddalają się w stronę drogi.",
	"Na paśmie nie ma już nikogo.",
	"Tylko ty, przy konsoli, która niczego nie odbiera.",
]

# --- Stale techniczne ---
const SAVE_PATH := "user://save.cfg"
const LOG_PATH := "user://playtest_log.txt"   # dziennik testow: co gracz robil i kiedy
const SCREEN := Vector2(1280, 720)
const BAND := Rect2(90, 190, 1100, 230)
const MIX_RATE := 22050.0
const BARS := 220

const C_BG := Color(0.03, 0.05, 0.04)
const C_DIM := Color(0.15, 0.35, 0.22)
const C_MAIN := Color(0.35, 0.95, 0.55)
const C_HOT := Color(1.0, 0.75, 0.25)
const C_ODD := Color(0.75, 0.55, 1.0)
const C_BG_DEEP := Color(0.02, 0.035, 0.07)
const C_DIM_DEEP := Color(0.14, 0.28, 0.42)
const C_MAIN_DEEP := Color(0.4, 0.8, 1.0)
const C_BG_DEAD := Color(0.04, 0.032, 0.045)
const C_DIM_DEAD := Color(0.3, 0.26, 0.36)
const C_MAIN_DEAD := Color(0.82, 0.78, 0.9)


class Sig:
	var freq := 0.5
	var width := 0.014
	var drift := 0.0
	var value := 5
	var need := 2.0
	var progress := 0.0
	var label := ""
	var rare := false
	var anomaly := false
	var hopper := false
	var sender := ""         # przechwycona wiadomosc: id nadawcy
	var bait := false         # martwe pasmo: widac na ekranie, ale to nie jest sygnal
	var next_freq := 0.5      # dokad skoczy (widoczne z Namiernikiem)
	# glos
	var vseq: Array[String] = []
	var v_idx := 0
	var v_pos := 0.0
	var v_gap := 0.0
	var v_rate := 1.0
	var v_mix := 1.0          # 1 = sam glos, mniej = glos pod tonem
	var v_off := 0.0
	var v_lpa := 0.5
	var v_hp := 0.0
	var v_hpx := 0.0
	var v_lp1 := 0.0
	var v_lp2 := 0.0
	var v_rm := 0.0
	var digits := ""
	var burst := false
	var hop_t := 0.0
	var life := -1.0          # <0 = bez limitu
	# dzwiek
	var tone := 600.0
	var unit := 0.08
	var pattern := PackedByteArray()
	var phase := 0.0
	var phase2 := 0.0
	var env := 0.0
	var cur_inc := 0.0
	var cur_amp := 0.0


var state: State = State.TITLE
var dial := 0.5
var time_left := 0.0
var shift_no := 0
var shift_data := 0
var shift_count := 0
var total_data := 0
var levels: Array[int] = []
var fragments_got: Array[String] = []
var volume := 0.6
var band := 0                 # 0 = krotkie, 1 = glebokie

var signals: Array[Sig] = []
var spawn_cd := 0.0
var burst_cd := 0.0
var best: Sig = null
var best_strength := 0.0
var auto_targets: Array[Sig] = []
var log_lines: Array[String] = []

var combo := 0
var combo_t := 0.0
var best_combo := 0

var event_kind: Ev = Ev.NONE
var event_t := 0.0
var event_at := -1.0          # time_left, przy ktorym startuje zdarzenie
var event_next: Ev = Ev.NONE
var anomaly_at := -1.0
var storm_clock := 0.0

var just_finished := false
var new_fragment := ""
var reset_armed := false

var dragging := false
var key_hold := 0.0
var manual_t := 0.0           # czas od ostatniego recznego strojenia
var scan_cd := 0.0
var noise_bars := PackedFloat32Array()
var bars_cd := 0.0
var pm := C_MAIN              # kolory biezacego pasma
var pd := C_DIM

var player: AudioStreamPlayer
var playback: AudioStreamGeneratorPlayback
var t_audio := 0.0
var lp := 0.0
var blip_left := 0.0
var blip_len := 0.12
var blip_freq := 880.0
var blip_phase := 0.0

var btn_start: Button
var btn_reset: Button
var btn_band: Button
var btn_up: Array[Button] = []
var slider: HSlider
var slider_music: HSlider
var music_volume := 0.7
var mus_players: Array[AudioStreamPlayer] = []
var mus_cur := 0                # ktory odtwarzacz gra teraz
var mus_track := ""
var mus_fade := 1.0             # 0..1 postep przejscia
var mus_lp: AudioEffectLowPassFilter
var mus_bus := -1
var mus_cut := 20000.0
var mus_db := MUSIC_DB_MENU
var mus_wob := 0.0
var music_code := true          # true = muzyka z kodu tam, gdzie jest dostepna
var code_music: CodeMusic
var code_pb: AudioStreamGeneratorPlayback
var code_player := -1            # ktory odtwarzacz gra muzyke z kodu
var mus_note := ""
var mus_note_t := 0.0

var st: Station
var btn_act: Array[Button] = []
var act_ids: Array[String] = []
var act_refresh := 0.0
var msg_text := ""
var msg_t := 0.0
var flash_t := 0.0
var sleep_armed := false
var hum_phase := 0.0

var font: Font
var font_k := 1.0
var crt_mat: ShaderMaterial
var glitch := 0.0
var dim := 0.0
var dim_kick := 0.0

# samouczek pierwszej nocy (99 = zakonczony) i jednorazowe podpowiedzi
var tut := 99
var hint_text := ""
var hint_t := 0.0
var lock_logged := false

var scare_cd := 25.0
var scare_kind := ""
var scare_t := 0.0
var scare_text := ""
var scare_dir := 1.0
var knock_left := 0
var knock_t := 0.0
var glitch_kick := 0.0
var penalties := 0            # ile razy tej nocy cos usiadlo do konsoli
var force_end := false

# spotkanie z obecnoscia
var enc_on := false
var enc_dial := 0.5
var enc_freq := 0.5
var enc_prog := 0.0
var enc_left := 0.0
var enc_clock := 0.0
var enc_strength := 0.0
var enc_sig: Sig
var voice: Dictionary = {}     # slowo -> probki (PackedFloat32Array)
var voice_ok := false
var os_sig: Sig               # jednorazowy szept (straszaki)
var enc_mode := 0             # 0 = Strojenie (zlap sygnal), 1 = Cisza (uciekaj przed nim)
var enc_lunge_cd := 2.5
var enc_lunge_t := 0.0
var enc_lunge_dir := 1.0
var shop_page := 0
# rozdzial III
var enc_freq2 := 0.5          # Zamiana: falszywy sygnal
var enc_ph1 := 0.0
var enc_ph2 := 0.0
var enc_fake_prog := 0.0
var enc_fake_t := 0.0
var enc_fake_env := 0.0
var enc_strength2 := 0.0
var hb_clock := 0.0           # rytm serca w spotkaniu (liczony w petli dzwieku)
var hb_ph := 0.0
var enc_fake: Sig
var final_night := false
var relief_stage := 0
var relief_t := 0.0
var ending_kind := ""
var end_t := 0.0
var end_sig: Sig
var day_note := ""
var loc_t := 0.0
var loc_marks: Array = []     # [czestotliwosc, zycie]
# dziennik i wiadomosci
var night_msgs: Array[String] = []
var log_tab := 0
var log_scroll := 0.0
var log_total_h := 0.0
var log_from: State = State.STATION
var btn_log: Button
var btn_back: Button
var btn_tabs: Array[Button] = []
var btn_page: Button


func _ready() -> void:
	randomize()
	# czcionka terminala; gdyby pliku nie bylo, gra dziala na domyslnej
	font = ThemeDB.fallback_font
	if ResourceLoader.exists(FONT_PATH):
		font = load(FONT_PATH)
		font_k = FONT_SCALE
	var th := Theme.new()
	th.default_font = font
	theme = th
	_style_buttons()
	levels.resize(UPS.size())
	levels.fill(0)
	noise_bars.resize(BARS)
	_regen_bars()
	st = Station.new()
	st.font_k = font_k
	st.message.connect(_say)
	st.penalty.connect(_on_penalty)
	st.thud.connect(_on_thud)
	st.action_done.connect(_on_action_done)
	st.encounter.connect(_enc_start)
	enc_sig = Sig.new()
	enc_sig.anomaly = true
	enc_sig.tone = 120.0
	enc_sig.unit = 0.2
	_make_pattern(enc_sig, 0.8)
	_load_voice()
	if voice_ok:
		enc_sig.vseq = ["sluchamy", "__", "nie_odpowiadaj", "__"]
		enc_sig.v_rate = 0.62
		enc_sig.v_mix = 0.55
	os_sig = Sig.new()
	enc_fake = Sig.new()
	enc_fake.anomaly = true
	enc_fake.tone = 150.0
	enc_fake.unit = 0.2
	_make_pattern(enc_fake, 1.0)
	end_sig = Sig.new()
	_load_game()
	tut = 99 if (shift_no > 0 or st.flags.has("tut_done")) else 0

	var gen := AudioStreamGenerator.new()
	gen.mix_rate = MIX_RATE
	gen.buffer_length = 0.1
	player = AudioStreamPlayer.new()
	player.stream = gen
	add_child(player)
	player.play()
	playback = player.get_stream_playback() as AudioStreamGeneratorPlayback

	btn_start = _make_button(Vector2(490, 636), Vector2(300, 56), 20)
	btn_start.pressed.connect(_on_start_pressed)
	btn_reset = _make_button(Vector2(960, 648), Vector2(230, 40), 15)
	btn_reset.pressed.connect(_on_reset_pressed)
	btn_band = _make_button(Vector2(840, 642), Vector2(350, 44), 16)
	btn_band.pressed.connect(_on_band_pressed)
	btn_page = _make_button(Vector2(840, 600), Vector2(350, 36), 15)
	btn_page.pressed.connect(_on_page_pressed)
	btn_log = _make_button(Vector2(990, 24), Vector2(200, 38), 16)
	btn_log.pressed.connect(_open_log)
	btn_back = _make_button(Vector2(990, 96), Vector2(200, 38), 16)
	btn_back.text = "Wróć  [Esc]"
	btn_back.pressed.connect(_close_log)
	for i in 3:
		var tb := _make_button(Vector2(90 + i * 250, 96), Vector2(230, 38), 16)
		tb.text = ["Fragmenty", "Wiadomości", "Taśmy i notatki"][i]
		tb.pressed.connect(_set_log_tab.bind(i))
		btn_tabs.append(tb)
	for i in UPS.size():
		@warning_ignore("integer_division")
		var slot := i % SHOP_PAGE_SIZE
		@warning_ignore("integer_division")
		var pos := Vector2(90 + (slot % 2) * 560, 290 + (slot / 2) * 52)
		var b := _make_button(pos, Vector2(540, 46), 15)
		b.pressed.connect(_buy.bind(i))
		btn_up.append(b)
	for i in 3:
		var a := _make_button(Vector2(40, 250 + i * 58), Vector2(280, 48), 15)
		a.pressed.connect(_on_act_pressed.bind(i))
		a.visible = false
		btn_act.append(a)
		act_ids.append("")

	slider = HSlider.new()
	slider.position = Vector2(190, 654)
	slider.size = Vector2(220, 24)
	slider.min_value = 0.0
	slider.max_value = 1.0
	slider.step = 0.05
	slider.value = volume
	slider.focus_mode = Control.FOCUS_NONE
	slider.value_changed.connect(_on_volume_changed)
	slider.drag_ended.connect(_on_volume_drag_ended)
	add_child(slider)

	slider_music = HSlider.new()
	slider_music.position = Vector2(190, 616)
	slider_music.size = Vector2(220, 24)
	slider_music.min_value = 0.0
	slider_music.max_value = 1.0
	slider_music.step = 0.05
	slider_music.value = music_volume
	slider_music.focus_mode = Control.FOCUS_NONE
	slider_music.value_changed.connect(_on_music_volume_changed)
	slider_music.drag_ended.connect(_on_volume_drag_ended)
	add_child(slider_music)
	_setup_music()
	_apply_volume()

	# kineskop: nakladka na caly obraz
	var layer := CanvasLayer.new()
	layer.layer = 10
	add_child(layer)
	var crt := ColorRect.new()
	crt.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	crt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	crt_mat = ShaderMaterial.new()
	crt_mat.shader = load("res://crt.gdshader")
	crt.material = crt_mat
	layer.add_child(crt)

	_set_state(State.TITLE)


func _box(bg: Color, border: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(2)
	sb.set_content_margin_all(6.0)
	return sb


func _pal_main() -> Color:
	return [C_MAIN, C_MAIN_DEEP, C_MAIN_DEAD][clampi(band, 0, 2)]


func _pal_dim() -> Color:
	return [C_DIM, C_DIM_DEEP, C_DIM_DEAD][clampi(band, 0, 2)]


func _style_buttons() -> void:
	# przyciski jak pola terminala: ramka w kolorze pasma, bez szarych plytek
	var main_c := _pal_main()
	var dim_c := _pal_dim()
	theme.set_stylebox("normal", "Button", _box(Color(0, 0, 0, 0.35), dim_c.lerp(main_c, 0.35)))
	theme.set_stylebox("hover", "Button", _box(Color(main_c, 0.12), main_c))
	theme.set_stylebox("pressed", "Button", _box(Color(main_c, 0.25), main_c))
	theme.set_stylebox("disabled", "Button", _box(Color(0, 0, 0, 0.2), Color(dim_c, 0.5)))
	theme.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	theme.set_color("font_color", "Button", main_c)
	theme.set_color("font_hover_color", "Button", Color.WHITE)
	theme.set_color("font_pressed_color", "Button", Color.WHITE)
	theme.set_color("font_disabled_color", "Button", dim_c.lerp(main_c, 0.35))


func _make_button(pos: Vector2, sz: Vector2, font_size: int) -> Button:
	var b := Button.new()
	b.position = pos
	b.size = sz
	b.focus_mode = Control.FOCUS_NONE
	b.clip_text = true
	b.add_theme_font_size_override("font_size", int(font_size * font_k))
	add_child(b)
	return b


# ---------------------------------------------------------------- zapis / ustawienia

func _apply_volume() -> void:
	AudioServer.set_bus_mute(0, volume <= 0.001)
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(volume, 0.001)))


func _on_music_volume_changed(v: float) -> void:
	music_volume = v


func _setup_music() -> void:
	# osobna szyna, zeby filtr dzialal tylko na muzyke, a nie na radio
	mus_bus = AudioServer.bus_count
	AudioServer.add_bus(mus_bus)
	AudioServer.set_bus_name(mus_bus, "Muzyka")
	AudioServer.set_bus_send(mus_bus, "Master")
	mus_lp = AudioEffectLowPassFilter.new()
	mus_lp.cutoff_hz = 20000.0
	AudioServer.add_bus_effect(mus_bus, mus_lp)
	for i in 2:
		var pl := AudioStreamPlayer.new()
		pl.bus = "Muzyka"
		pl.volume_db = -80.0
		add_child(pl)
		mus_players.append(pl)


func _music_want() -> String:
	if state == State.TITLE or state == State.STATION or state == State.LOG:
		return "tytul"
	return ["r1", "r2", "r3"][clampi(band, 0, 2)]


func _music_tick(delta: float) -> void:
	if mus_players.is_empty():
		return
	if state == State.ENDING:
		# zakonczenie: muzyka milknie, zostaje radio
		for pl in mus_players:
			pl.volume_db = move_toward(pl.volume_db, -80.0, delta * 20.0)
		return
	var want := _music_want()
	var use_code := music_code and MUSIC_CODE_TRACKS.has(want)
	var key := want + (":kod" if use_code else "")
	if key != mus_track and (use_code or ResourceLoader.exists(MUSIC[want])):
		mus_track = key
		mus_cur = 1 - mus_cur
		var pl := mus_players[mus_cur]
		if code_player == mus_cur:
			code_player = -1
			code_pb = null
		if use_code:
			var gen := AudioStreamGenerator.new()
			gen.mix_rate = CodeMusic.SR
			gen.buffer_length = 0.3
			pl.stream = gen
			code_music = CodeMusic.new()
			code_music.set_mode(int(MUSIC_CODE_MODE[want]))
		else:
			var stream: AudioStream = load(MUSIC[want])
			if stream is AudioStreamOggVorbis:
				(stream as AudioStreamOggVorbis).loop = true
			pl.stream = stream
		pl.volume_db = -80.0
		pl.play()
		if use_code:
			code_player = mus_cur
			code_pb = pl.get_stream_playback() as AudioStreamGeneratorPlayback
		mus_fade = 0.0
	mus_fade = minf(mus_fade + delta / MUSIC_XFADE, 1.0)

	# docelowa glosnosc i barwa zaleza od tego, co dzieje sie w stacji
	var tdb := MUSIC_DB_MENU
	var tcut := 20000.0
	var twob := 0.0
	if state == State.NIGHT:
		tdb = MUSIC_DB_STATION
	elif state == State.SHIFT:
		tdb = MUSIC_DB_CONSOLE
	if state == State.NIGHT or state == State.SHIFT:
		tcut = lerpf(14000.0, 6000.0, dread())
		if st.pres_room >= 0:
			tcut = 1800.0          # cos jest w stacji: muzyka gestnieje i plywa
			twob = 1.0
		if not st.power:
			tcut = 380.0           # bez pradu wszystko slychac jak przez sciane
			tdb -= 4.0
		if enc_on:
			tcut = 500.0
			tdb -= 8.0
			twob = 1.0
		if flash_t > 0.0:
			tdb -= 20.0
	var k := clampf(delta * 3.0, 0.0, 1.0)
	mus_db = lerpf(mus_db, tdb, k)
	mus_cut = exp(lerpf(log(mus_cut), log(tcut), k))
	mus_lp.cutoff_hz = mus_cut
	mus_wob = lerpf(mus_wob, twob, k)

	var vol_db := mus_db + linear_to_db(maxf(music_volume, 0.001))
	var wob := 1.0 - mus_wob * (0.025 + 0.02 * sin(Time.get_ticks_msec() * 0.0021))
	for i in 2:
		var pl := mus_players[i]
		if pl.stream == null:
			continue
		var f := mus_fade if i == mus_cur else 1.0 - mus_fade
		pl.volume_db = vol_db + linear_to_db(maxf(f, 0.0001))
		pl.pitch_scale = wob
		if i != mus_cur and mus_fade >= 1.0 and pl.playing:
			pl.stop()
			if i == code_player:
				code_player = -1
				code_pb = null

	# muzyka z kodu: dolicz tyle probek, ile odtwarzacz potrzebuje
	if code_pb != null and code_music != null:
		var night := state == State.NIGHT or state == State.SHIFT
		code_music.dread = dread() if night else 0.0
		code_music.presence = 1.0 if (night and (st.pres_room >= 0 or enc_on)) else 0.0
		var n := code_pb.get_frames_available()
		for j in n:
			var v := code_music.next()
			code_pb.push_frame(Vector2(v, v))
	mus_note_t = maxf(mus_note_t - delta, 0.0)


func _toggle_music_source() -> void:
	music_code = not music_code
	mus_note = "MUZYKA: %s" % ("Z KODU" if music_code else "SUNO")
	mus_note_t = 2.5
	_save_game()


func _on_volume_changed(v: float) -> void:
	volume = v
	_apply_volume()


func _on_volume_drag_ended(_changed: bool) -> void:
	_save_game()


func _save_game() -> void:
	var cf := ConfigFile.new()
	cf.set_value("game", "total_data", total_data)
	cf.set_value("game", "shift_no", shift_no)
	cf.set_value("game", "levels", levels)
	cf.set_value("game", "fragments", fragments_got)
	cf.set_value("game", "band", band)
	cf.set_value("game", "flags", st.flags)
	cf.set_value("game", "visited", st.visited)
	cf.set_value("settings", "volume", volume)
	cf.set_value("settings", "music", music_volume)
	cf.set_value("settings", "music_code", music_code)
	cf.save(SAVE_PATH)


func _load_game() -> void:
	var cf := ConfigFile.new()
	if cf.load(SAVE_PATH) != OK:
		return
	total_data = int(cf.get_value("game", "total_data", 0))
	shift_no = int(cf.get_value("game", "shift_no", 0))
	var lv: Array = cf.get_value("game", "levels", [])
	for i in mini(lv.size(), levels.size()):
		levels[i] = int(lv[i])
	var fr: Array = cf.get_value("game", "fragments", [])
	fragments_got.clear()
	for f in fr:
		fragments_got.append(str(f))
	band = int(cf.get_value("game", "band", 0))
	var fl: Dictionary = cf.get_value("game", "flags", {})
	st.flags = fl
	var vis: Array = cf.get_value("game", "visited", [])
	for i in mini(vis.size(), st.visited.size()):
		st.visited[i] = bool(vis[i])
	st.visited[Station.R_RADIO] = true
	if levels[U_DEEP] == 0:
		band = 0
	if band == 2 and levels[U_TX] == 0:
		band = 1
	volume = clampf(float(cf.get_value("settings", "volume", 0.6)), 0.0, 1.0)
	music_volume = clampf(float(cf.get_value("settings", "music", 0.7)), 0.0, 1.0)
	music_code = bool(cf.get_value("settings", "music_code", true))


func _on_reset_pressed() -> void:
	if not reset_armed:
		reset_armed = true
		btn_reset.text = "Na pewno? Kliknij ponownie"
		return
	_do_reset()


func _do_reset() -> void:
	# stary zapis nie ginie: zostaje jako kopia obok
	if FileAccess.file_exists(SAVE_PATH):
		var stamp := Time.get_datetime_string_from_system().replace(":", "-")
		DirAccess.copy_absolute(ProjectSettings.globalize_path(SAVE_PATH), ProjectSettings.globalize_path("user://save_backup_%s.cfg" % stamp))
	_plog("--- NOWA GRA ---")
	tut = 0
	total_data = 0
	shift_no = 0
	band = 0
	levels.fill(0)
	fragments_got.clear()
	st.flags.clear()
	st.visited.fill(false)
	st.visited[Station.R_RADIO] = true
	_save_game()
	_set_state(State.TITLE)


func _on_page_pressed() -> void:
	shop_page = 1 - shop_page
	_set_state(State.STATION)


func _on_band_pressed() -> void:
	var top := 2 if levels[U_TX] > 0 else 1
	band = (band + 1) % (top + 1)
	_save_game()
	_set_state(State.STATION)


# ---------------------------------------------------------------- stan gry

func _set_state(s: State) -> void:
	state = s
	reset_armed = false
	var menu := s == State.TITLE or s == State.STATION
	btn_start.visible = menu
	slider.visible = menu
	slider_music.visible = menu
	for a in btn_act:
		a.visible = false
	act_refresh = 0.0
	sleep_armed = false
	btn_reset.visible = s == State.TITLE and shift_no > 0
	btn_reset.text = "Nowa gra (kasuje zapis)"
	btn_band.visible = s == State.STATION and levels[U_DEEP] > 0
	btn_band.text = "Pasmo: %s  (zmień)" % ["KRÓTKIE", "GŁĘBOKIE", "MARTWE"][clampi(band, 0, 2)]
	if s == State.TITLE:
		btn_start.text = "Rozpocznij zmianę" if shift_no == 0 else "Kontynuuj"
		if st.flags.has("ended"):
			btn_start.text = "Nowa gra"
			btn_reset.visible = false
	elif s == State.ENDING:
		btn_start.visible = false
	else:
		btn_start.text = "Noc %d  >" % (shift_no + 1)
	if levels[U_DEEP] == 0:
		shop_page = 0
	for i in btn_up.size():
		@warning_ignore("integer_division")
		btn_up[i].visible = s == State.STATION and (i / SHOP_PAGE_SIZE) == shop_page
	btn_page.visible = s == State.STATION and levels[U_DEEP] > 0
	btn_log.visible = s == State.STATION or (s == State.TITLE and shift_no > 0)
	btn_log.text = "DZIENNIK" + (("  (+%d)" % night_msgs.size()) if (s == State.STATION and not night_msgs.is_empty()) else "")
	btn_back.visible = s == State.LOG
	for i in btn_tabs.size():
		btn_tabs[i].visible = s == State.LOG
		btn_tabs[i].text = ("> " if i == log_tab else "") + ["Fragmenty", "Wiadomości", "Taśmy i notatki"][i]
	btn_page.text = "Sprzęt: %s  (zmień)" % ("ROZDZIAŁ II-III" if shop_page == 1 else "ROZDZIAŁ I")
	pm = _pal_main()
	pd = _pal_dim()
	_style_buttons()
	_refresh_buttons()


func _on_start_pressed() -> void:
	if state == State.ENDING:
		_set_state(State.TITLE)
		return
	if state == State.TITLE and st.flags.has("ended"):
		_do_reset()
		_start_shift()
		return
	if state == State.TITLE and shift_no > 0:
		just_finished = false
		new_fragment = ""
		_set_state(State.STATION)
	else:
		_start_shift()


func shift_length() -> float:
	return SHIFT_TIME + 10.0 * levels[U_TIME]


func frag_cap() -> int:
	return [SHALLOW_FRAGS, DEEP_FRAGS, FRAGMENTS.size()][clampi(band, 0, 2)]


func _start_shift() -> void:
	shift_no += 1
	shift_data = 0
	shift_count = 0
	time_left = shift_length()
	signals.clear()
	log_lines.clear()
	best = null
	best_strength = 0.0
	auto_targets.clear()
	combo = 0
	combo_t = 0.0
	best_combo = 0
	dragging = false
	key_hold = 0.0
	manual_t = 0.0
	scan_cd = 0.0
	burst_cd = randf_range(6.0, 10.0)
	new_fragment = ""

	event_kind = Ev.NONE
	event_t = 0.0
	event_at = -1.0
	if shift_no >= EVENTS_FROM_SHIFT and randf() < 0.7:
		event_at = randf_range(25.0, time_left - 15.0)
		event_next = Ev.STORM if randf() < 0.5 else Ev.WINDOW

	anomaly_at = -1.0
	if shift_no >= ANOMALY_FROM_SHIFT and fragments_got.size() < frag_cap():
		anomaly_at = time_left * randf_range(0.45, 0.8)

	final_night = band == 2 and fragments_got.size() >= FRAGMENTS.size()
	relief_stage = 0
	relief_t = 0.0
	day_note = ""
	loc_t = 0.0
	loc_marks.clear()
	night_msgs.clear()
	if final_night:
		event_at = -1.0
		anomaly_at = -1.0
	else:
		for i in max_signals():
			_spawn()
		if band == 2:
			for i in BAIT_COUNT:
				_spawn_bait()
	spawn_cd = 1.0
	st.k7_open = st.flags.has("k7_open")
	st.final_night = final_night
	st.relief_room = -1
	st.relief_door = false
	st.frags = fragments_got.size()
	st.move_time = 1.3 * (1.0 - 0.15 * levels[U_LIGHTS])
	st.pres_step = 13.0 + 3.0 * levels[U_LOCKS]
	st.start_night(shift_no, shift_length() + NIGHT_SLACK)
	msg_text = "Noc %d. Konsola czeka w pokoju radiowym." % shift_no
	if final_night:
		msg_text = "Noc %d. Na wszystkich pasmach cisza. Drogą do stacji ktoś idzie." % shift_no
	elif band == 2 and not st.flags.has("k7_msg"):
		st.flags["k7_msg"] = true
		msg_text = "W piwnicy są drzwi, których wczoraj nie było."
	msg_t = 8.0
	flash_t = 0.0
	enc_on = false
	hint_t = 0.0
	lock_logged = false
	penalties = 0
	force_end = false
	scare_kind = ""
	scare_cd = randf_range(SCARE_GAP_MIN, SCARE_GAP_MAX)
	knock_left = 0
	if tut == 6:
		tut = 99
		st.flags["tut_done"] = true
	_plog("=== START NOCY: nasluch=%.0fs noc=%.0fs poziomy=%s" % [time_left, st.night_len, str(levels)])
	_set_state(State.NIGHT)


func _end_shift() -> void:
	total_data += shift_data
	signals.clear()
	best = null
	best_strength = 0.0
	auto_targets.clear()
	event_kind = Ev.NONE
	just_finished = true
	if tut < 6:
		tut = 6
	_plog("=== KONIEC NOCY: dane=%d sygnaly=%d seria=%d niewykorzystany_nasluch=%.0fs zegar=%s fragmenty=%d" % [shift_data, shift_count, best_combo, maxf(time_left, 0.0), _clock(), fragments_got.size()])
	_save_game()
	_set_state(State.STATION)


func antenna_mult() -> float:
	return (1.0 + 0.15 * levels[U_ANT]) * (1.0 if st.antenna_ok else 0.5)


func decode_speed() -> float:
	return 1.0 + 0.25 * levels[U_DEC]


func max_signals() -> int:
	return 3 + levels[U_CH] + (2 if event_kind == Ev.WINDOW else 0)


func auto_slots() -> int:
	if band == 2:
		return 0   # automaty czytaja widmo, a widmo na martwym pasmie klamie
	return (1 if levels[U_AUTO] > 0 else 0) + (levels[U_AUTO2] if levels[U_AUTO] > 0 else 0)


func combo_mult() -> float:
	return 1.0 + COMBO_STEP * mini(combo, 10)


func up_cost(i: int) -> int:
	return int(round(float(UPS[i]["base"]) * pow(float(UPS[i]["growth"]), levels[i])))


func up_unlocked(i: int) -> bool:
	var u := UPS[i]
	if u.has("req") and levels[int(u["req"])] == 0:
		return false
	return shift_no >= int(u["shift"]) and fragments_got.size() >= int(u["frag"])


func up_maxed(i: int) -> bool:
	return levels[i] >= int(UPS[i]["max"])


func _buy(i: int) -> void:
	if not up_unlocked(i) or up_maxed(i):
		return
	var c := up_cost(i)
	if total_data >= c:
		total_data -= c
		levels[i] += 1
		_plog("zakup: %s -> poziom %d (zostalo %d)" % [UPS[i]["name"], levels[i], total_data])
		if i == U_TX:
			band = 2
			st.flags["k7_open"] = true
			day_note = "Nadajnik nadaje. Od tej nocy pasmo milknie."
		_save_game()
		_set_state(state)


func _refresh_buttons() -> void:
	for i in btn_up.size():
		var b := btn_up[i]
		var u := UPS[i]
		if not up_unlocked(i):
			if int(u["shift"]) > shift_no + 2 or (u.has("req") and levels[int(u["req"])] == 0 and int(u["frag"]) == 0):
				b.text = "- - -"   # za daleko, zeby zaprzatac tym glowe
			elif int(u["frag"]) > 0:
				b.text = "[ zablokowane ]  odbierz fragmenty transmisji: %d" % int(u["frag"])
			else:
				b.text = "[ zablokowane ]  dostępne po nocy %d" % int(u["shift"])
			b.disabled = true
		elif up_maxed(i):
			b.text = "%s  MAX  -  %s" % [u["name"], u["desc"]]
			b.disabled = true
		else:
			var c := up_cost(i)
			b.text = "%s  %d/%d  -  %s  -  %d" % [u["name"], levels[i], int(u["max"]), u["desc"], c]
			b.disabled = total_data < c


# ---------------------------------------------------------------- sygnaly

func _free_freq() -> float:
	var f := 0.5
	for attempt in 20:
		f = randf_range(0.05, 0.95)
		var ok := true
		for o in signals:
			if absf(o.freq - f) < 0.07:
				ok = false
				break
		if ok:
			break
	return f


func _make_pattern(s: Sig, density: float) -> void:
	var n := randi_range(12, 20)
	s.pattern.resize(n + 4)
	for i in n:
		s.pattern[i] = 1 if randf() < density else 0


func _spawn() -> void:
	var s := Sig.new()
	s.freq = _free_freq()
	var deep := band == 1
	var rare_chance := 0.35 if levels[U_NIGHT] > 0 else 0.15
	if band == 2:
		_spawn_dead(s, rare_chance)
		_maybe_sender(s)
		signals.append(s)
		return
	var roll := randf()
	if shift_no == 1:
		roll = 1.0   # pierwsza noc: same zwykle, nieruchome sygnaly
	if deep and roll < 0.22:
		# skaczacy: co kilka sekund zmienia czestotliwosc, postep zostaje
		s.hopper = true
		s.width = 0.012
		s.value = randi_range(30, 40)
		s.need = 3.0
		s.hop_t = randf_range(3.0, 4.5)
		s.label = "przekaz skaczący"
		s.tone = randf_range(900.0, 1100.0)
		s.unit = randf_range(0.04, 0.06)
		_plan_hop(s)
	elif roll < 0.22 + rare_chance:
		s.rare = true
		s.width = 0.008
		s.drift = randf_range(0.004, 0.008) * (1.0 if randf() < 0.5 else -1.0)
		s.value = randi_range(25, 40)
		s.need = 3.5
		s.label = (DEEP_RARE if deep else RARE).pick_random()
		if voice_ok and (s.label == "stacja numeryczna" or s.label == "rozkaz szyfrowany"):
			_make_numbers(s)
		elif voice_ok and s.label == "głos spod lodu":
			s.vseq = ["operator", "_", "k7", "__", "sluchamy", "__", "__"]
			s.v_rate = 0.82
		s.tone = randf_range(300.0, 450.0)
		s.unit = randf_range(0.10, 0.16)
	else:
		s.width = 0.014
		if shift_no > 1 and randf() < 0.3:
			s.drift = randf_range(0.001, 0.003) * (1.0 if randf() < 0.5 else -1.0)
		s.value = randi_range(5, 10)
		s.need = 1.8
		s.label = (DEEP_COMMON if deep else COMMON).pick_random()
		s.tone = randf_range(500.0, 850.0)
		s.unit = randf_range(0.06, 0.10)
	_make_pattern(s, 0.55)
	_maybe_sender(s)
	signals.append(s)


func _spawn_dead(s: Sig, rare_chance: float) -> void:
	# martwe pasmo: prawdziwych sygnalow nie widac na ekranie, tylko slychac
	if randf() < rare_chance:
		s.rare = true
		s.width = 0.011
		s.drift = randf_range(0.002, 0.005) * (1.0 if randf() < 0.5 else -1.0)
		s.value = randi_range(25, 40)
		s.need = 3.0
		s.label = DEAD_RARE.pick_random()
		if voice_ok and (s.label == "stacja numeryczna" or s.label == "twój głos"):
			_make_numbers(s)
		elif voice_ok:
			s.vseq = ["operator", "_", "operator", "__", "k7", "__"]
			s.v_rate = 0.75
		s.tone = randf_range(260.0, 380.0)
		s.unit = randf_range(0.12, 0.18)
	else:
		s.width = 0.016
		if randf() < 0.3:
			s.drift = randf_range(0.001, 0.003) * (1.0 if randf() < 0.5 else -1.0)
		s.value = randi_range(5, 10)
		s.need = 1.8
		s.label = DEAD_COMMON.pick_random()
		s.tone = randf_range(420.0, 700.0)
		s.unit = randf_range(0.08, 0.14)
	_make_pattern(s, 0.5)


func _spawn_bait() -> void:
	var s := Sig.new()
	s.bait = true
	s.freq = _free_freq()
	s.width = 0.014
	s.drift = randf_range(0.0, 0.002) * (1.0 if randf() < 0.5 else -1.0)
	s.need = 1.5
	s.label = "???"
	_make_pattern(s, 0.0)
	signals.append(s)


func _bait_sprung(s: Sig) -> void:
	signals.erase(s)
	if s == best:
		best = null
		best_strength = 0.0
	flash_t = 0.35
	glitch_kick = 0.8
	_blip(60.0, 0.7)
	_log("... to nie był sygnał ...")
	_whisper("sluchamy")
	st.spawn_presence(Station.R_HALL)
	_hint("bait", "To była przynęta. Na martwym paśmie ufaj uszom, nie ekranowi.")
	_plog("przyneta zdekodowana")


func _sender_next(sd: Dictionary) -> int:
	# indeks kolejnej wiadomosci nadawcy, jesli moze przyjsc dzis na tym pasmie; inaczej -1
	var n := int(st.flags.get("inbox_" + String(sd["id"]), 0))
	var msgs: Array = sd["msgs"]
	if n >= msgs.size():
		return -1
	if shift_no < int(sd["start"]):
		return -1
	# odstep liczony od nocy, w ktorej przyszla poprzednia wiadomosc
	if n > 0 and shift_no < int(st.flags.get("inboxn_" + String(sd["id"]), 0)) + int(sd["gap"]):
		return -1
	if band < int(msgs[n][0]):
		return -1
	return n


func _maybe_sender(s: Sig) -> void:
	if not s.rare or randf() > 0.6:
		return
	var pool: Array[Dictionary] = []
	for sd in SENDERS:
		if _sender_next(sd) < 0:
			continue
		var busy := false
		for o in signals:
			if o.sender == String(sd["id"]):
				busy = true
		if not busy:
			pool.append(sd)
	if pool.is_empty():
		return
	var sd: Dictionary = pool.pick_random()
	s.sender = String(sd["id"])
	s.label = String(sd["name"])
	s.digits = ""
	# glos nadawcy, jesli jego nagrania sa w projekcie; inaczej zwykly ton
	var seq: Array[String] = []
	var spoken := 0
	for k in sd["voice"]:
		var key := String(k)
		if key == "_" or key == "__" or voice.has(key):
			seq.append(key)
			if voice.has(key):
				spoken += 1
	s.vseq = seq if spoken > 0 else ([] as Array[String])
	s.v_idx = 0
	s.v_rate = 1.0


func _deliver(id: String) -> String:
	for sd in SENDERS:
		if String(sd["id"]) != id:
			continue
		var n := int(st.flags.get("inbox_" + id, 0))
		var msgs: Array = sd["msgs"]
		if n >= msgs.size():
			return ""
		st.flags["inbox_" + id] = n + 1
		st.flags["inboxn_" + id] = shift_no
		var txt := String(msgs[n][1])
		night_msgs.append("%s: %s" % [sd["name"], txt])
		_plog("wiadomosc: %s %d/%d" % [id, n + 1, msgs.size()])
		return txt
	return ""


func _plan_hop(s: Sig) -> void:
	var jump := randf_range(0.06, 0.14) * (1.0 if randf() < 0.5 else -1.0)
	if s.freq + jump < 0.05 or s.freq + jump > 0.95:
		jump = -jump
	s.next_freq = s.freq + jump


func _spawn_burst() -> void:
	# impuls: krotko zyje, duzo daje
	var s := Sig.new()
	s.burst = true
	s.freq = _free_freq()
	s.width = 0.014
	s.value = randi_range(50, 70)
	s.need = 1.4
	s.life = 7.0 + 3.0 * levels[U_HYDRO]
	s.label = "IMPULS"
	s.tone = randf_range(1200.0, 1400.0)
	s.unit = 0.035
	_make_pattern(s, 0.8)
	signals.append(s)
	_log("! impuls na %s - %d s !" % [_mhz(s.freq), int(s.life)])
	_blip(1320.0, 0.25)


func _spawn_anomaly() -> void:
	var s := Sig.new()
	s.anomaly = true
	s.freq = _free_freq()
	s.width = 0.007 * (1.0 + 0.5 * levels[U_ANOM])
	s.drift = randf_range(0.005, 0.008) * (1.0 if randf() < 0.5 else -1.0)
	s.value = 50
	s.need = 4.0
	s.life = ANOMALY_LIFE
	s.label = "FRAGMENT TRANSMISJI"
	s.tone = randf_range(170.0, 220.0) * (0.6 if band == 1 else 1.0)
	s.unit = randf_range(0.22, 0.3)
	_make_pattern(s, 0.7)
	if voice_ok:
		s.vseq = ["sluchamy", "__", "k7", "_", "operator", "__", "nie_odpowiadaj", "__", "__"]
		s.v_rate = 0.7
		s.v_mix = 0.6
	signals.append(s)
	_log("... coś nowego na paśmie ...")


func _strength(s: Sig) -> float:
	var w := s.width * antenna_mult()
	return clampf(1.0 - absf(dial - s.freq) / w, 0.0, 1.0)


func _log(line: String) -> void:
	log_lines.append(line)
	if log_lines.size() > 4:
		log_lines.remove_at(0)


func _update_signals(delta: float, manual: bool) -> void:
	var storm := event_kind == Ev.STORM
	if storm:
		storm_clock += delta
	best = null
	best_strength = 0.0
	var gone: Array[Sig] = []
	for s in signals:
		var v := s.drift
		if storm:
			v += sin(storm_clock * 2.3 + s.tone) * 0.012
		s.freq += v * delta
		if s.hopper:
			s.hop_t -= delta
			if s.hop_t <= 0.0:
				s.hop_t = randf_range(3.0, 4.5)
				s.freq = s.next_freq
				_plan_hop(s)
		if s.freq < 0.04 or s.freq > 0.96:
			s.drift = -s.drift
			s.freq = clampf(s.freq, 0.04, 0.96)
		if s.life >= 0.0:
			s.life -= delta
			if s.life < 0.0:
				gone.append(s)
				continue
		var sv := _strength(s)
		if manual and sv > best_strength:
			best_strength = sv
			best = s
	for s in gone:
		signals.erase(s)
		auto_targets.erase(s)
		if s == best:
			best = null
			best_strength = 0.0
		if s.anomaly:
			_log("... sygnał zanikł ...")

	# AFC: gdy nie kreci sie recznie, wskaznik sam goni zlapany sygnal
	if levels[U_AFC] > 0 and best != null and best_strength >= LOCK_THRESHOLD and manual_t > 0.15:
		dial = move_toward(dial, best.freq, AFC_RATE[levels[U_AFC]] * delta)
		best_strength = _strength(best)

	# reczne dekodowanie
	if best != null and best_strength >= LOCK_THRESHOLD:
		best.progress += delta * best_strength * decode_speed()
		if best.progress >= best.need:
			if best.bait:
				_bait_sprung(best)
			else:
				_decoded(best, false)

	# automaty
	var slots := auto_slots()
	if slots > 0:
		for i in range(auto_targets.size() - 1, -1, -1):
			if not signals.has(auto_targets[i]):
				auto_targets.remove_at(i)
		if auto_targets.size() < slots:
			var pool: Array[Sig] = []
			for s in signals:
				if not s.rare and not s.anomaly and not s.hopper and not s.burst and not auto_targets.has(s):
					pool.append(s)
			while auto_targets.size() < slots and not pool.is_empty():
				var pick: Sig = pool.pick_random()
				pool.erase(pick)
				auto_targets.append(pick)
		for a in auto_targets.duplicate():
			a.progress += delta * AUTO_RATE * levels[U_AUTO]
			if a.progress >= a.need and signals.has(a):
				_decoded(a, true)

	# nowe sygnaly
	spawn_cd -= delta
	var normal := 0
	var baits := 0
	for s in signals:
		if s.bait:
			baits += 1
		elif not s.anomaly and not s.burst:
			normal += 1
	if final_night:
		return
	if normal < max_signals() and spawn_cd <= 0.0:
		_spawn()
		spawn_cd = 0.6 if event_kind == Ev.WINDOW else 1.2
	if band == 2 and baits < BAIT_COUNT and randf() < delta * 0.3:
		_spawn_bait()

	# Lokator: co kilka sekund przebiega po pasmie i na chwile zostawia znaczniki
	if band == 2 and levels[U_LOCATOR] > 0:
		var prev := fmod(loc_t, LOC_PERIOD) / 1.2
		loc_t += delta
		var cur := fmod(loc_t, LOC_PERIOD) / 1.2
		if cur <= 1.0:
			for s in signals:
				if not s.bait and s.freq >= minf(prev, cur) and s.freq < cur:
					loc_marks.append([s.freq, 2.0])
	for m in loc_marks:
		m[1] = float(m[1]) - delta
	loc_marks = loc_marks.filter(func(m: Array) -> bool: return float(m[1]) > 0.0)

	if band == 1:
		burst_cd -= delta
		if burst_cd <= 0.0:
			burst_cd = randf_range(9.0, 15.0)
			_spawn_burst()


func _decoded(s: Sig, by_auto: bool) -> void:
	var v := float(s.value) * (1.0 + 0.2 * levels[U_AMP])
	if levels[U_NIGHT] > 0:
		v *= 1.5
	if band == 1:
		v *= DEEP_MULT
	elif band == 2:
		v *= DEAD_MULT
	if event_kind == Ev.WINDOW:
		v *= 2.0
	if not by_auto:
		v *= combo_mult()
		combo += 1
		combo_t = COMBO_WINDOW
		best_combo = maxi(best_combo, combo)
	var gain := maxi(1, roundi(v))
	shift_data += gain
	shift_count += 1

	if s.anomaly:
		var idx := fragments_got.size()
		if idx < frag_cap():
			var txt := FRAGMENTS[idx]
			if txt.contains("%d"):
				txt = txt % shift_no
			fragments_got.append(txt)
			new_fragment = txt
		_log("%s  >>> FRAGMENT TRANSMISJI ODEBRANY <<<  +%d" % [_mhz(s.freq), gain])
		_blip(220.0, 0.6)
	else:
		var said := _deliver(s.sender) if s.sender != "" else ""
		if said != "":
			var short := said if said.length() <= 70 else said.substr(0, 68) + "..."
			_log("%s  %s: \"%s\"  +%d" % [_mhz(s.freq), s.label, short, gain])
		else:
			_log("%s  %s%s%s  +%d" % [_mhz(s.freq), "[auto] " if by_auto else "", s.label, ("  [" + s.digits + "]") if s.digits != "" else "", gain])
		if not by_auto:
			_blip(660.0 + 40.0 * mini(combo, 10), 0.12)

	signals.erase(s)
	auto_targets.erase(s)
	if s == best:
		best = null
		best_strength = 0.0
	spawn_cd = maxf(spawn_cd, 0.8)


func _update_events(delta: float) -> void:
	if event_kind != Ev.NONE:
		event_t -= delta
		if event_t <= 0.0:
			event_kind = Ev.NONE
	elif event_at > 0.0 and time_left <= event_at:
		event_at = -1.0
		event_kind = event_next
		event_t = EVENT_TIME
		storm_clock = 0.0
		_log("!!! %s !!!" % _event_name())

	if anomaly_at > 0.0 and time_left <= anomaly_at:
		anomaly_at = -1.0
		_spawn_anomaly()

	if combo > 0:
		combo_t -= delta
		if combo_t <= 0.0:
			combo = 0


func _event_name() -> String:
	match event_kind:
		Ev.STORM:
			return "BURZA JONOSFERYCZNA - sygnały pływają"
		Ev.WINDOW:
			return "OKNO PROPAGACJI - dane x2"
	return ""


func _scan_jump() -> void:
	# skok do najblizszego sygnalu, ktorego jeszcze nie trzymamy; anomalii skaner nie widzi
	var target: Sig = null
	var bd := 9.0
	for s in signals:
		if s.anomaly or auto_targets.has(s):
			continue
		if band == 2 and not s.bait:
			continue   # skaner czyta widmo, a widmo klamie: widzi tylko przynety
		if _strength(s) >= LOCK_THRESHOLD:
			continue
		var d := absf(s.freq - dial)
		if s.burst:
			d *= 0.3
		if d < bd:
			bd = d
			target = s
	if target != null:
		dial = target.freq
		scan_cd = SCAN_CD[levels[U_SCAN]]
		manual_t = 1.0
		_blip(1000.0, 0.05)


# ---------------------------------------------------------------- petla

func _process(delta: float) -> void:
	bars_cd -= delta
	if bars_cd <= 0.0:
		bars_cd = 0.07
		_regen_bars()

	if state == State.SHIFT or state == State.NIGHT:
		_night_tick(delta)
	elif state == State.ENDING:
		end_t += delta
		if end_t > _ending_total() + 2.0 and not btn_start.visible:
			btn_start.text = "Powrót do menu"
			btn_start.visible = true

	# zaklocenia obrazu: im blizej obecnosci, tym gorzej
	var want_glitch := 0.0
	var want_dim := 0.0
	if state == State.SHIFT or state == State.NIGHT:
		if st.pres_room >= 0:
			want_glitch = 0.1
			if st.path(st.pres_room, Station.R_RADIO).size() <= 1:
				want_glitch = 0.22
		if enc_on:
			want_glitch = 0.1 + 0.22 * (1.0 - clampf(enc_left / ENC_TIME, 0.0, 1.0))
		if flash_t > 0.0:
			want_glitch = 1.0
		if not st.power:
			want_dim = 1.0
	dim_kick = maxf(dim_kick - delta * 1.5, 0.0)
	want_dim = maxf(want_dim, dim_kick)
	glitch_kick = maxf(glitch_kick - delta * 1.2, 0.0)
	want_glitch = maxf(want_glitch, glitch_kick)
	glitch = lerpf(glitch, want_glitch, clampf(delta * 6.0, 0.0, 1.0))
	dim = lerpf(dim, want_dim, clampf(delta * 4.0, 0.0, 1.0))
	crt_mat.set_shader_parameter("glitch", glitch)
	crt_mat.set_shader_parameter("dim", dim)

	_music_tick(delta)
	_fill_audio()
	queue_redraw()


func _night_tick(delta: float) -> void:
	st.can_listen = time_left > 0.0
	st.frags = fragments_got.size()
	st.at_console = state == State.SHIFT
	st.update(delta)
	_scare_tick(delta)
	if enc_on:
		if st.enc_active and state == State.NIGHT:
			_enc_tick(delta)
		else:
			enc_on = false   # operator uciekl z pomieszczenia
	msg_t = maxf(msg_t - delta, 0.0)
	flash_t = maxf(flash_t - delta, 0.0)

	var radio_on := st.power and time_left > 0.0
	var at_console := state == State.SHIFT
	if at_console and radio_on:
		manual_t += delta
		scan_cd = maxf(scan_cd - delta, 0.0)
		var dir := 0.0
		if Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT):
			dir -= 1.0
		if Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT):
			dir += 1.0
		if dir != 0.0:
			# krotkie stukniecie = precyzyjnie, przytrzymanie = coraz szybciej
			key_hold += delta
			var k := clampf(key_hold / KEY_TUNE_RAMP, 0.0, 1.0)
			var spd := lerpf(KEY_TUNE_MIN, KEY_TUNE_MAX, k * k)
			if Input.is_physical_key_pressed(KEY_SHIFT):
				spd = KEY_TUNE_SLOW
			dial = clampf(dial + dir * spd * delta, 0.0, 1.0)
			manual_t = 0.0
		else:
			key_hold = 0.0
		if dragging:
			manual_t = 0.0
		time_left -= delta   # czas nasluchu plynie tylko przy konsoli

	# radio dziala takze, gdy operatora nie ma - wtedy pracuja tylko automaty
	if radio_on:
		_update_events(delta)
		_update_signals(delta, at_console)
	else:
		best = null
		best_strength = 0.0

	if at_console and time_left <= 0.0:
		_say("Dekoder przegrzany. Do rana nic już nie odbierze.")
		_leave_console()

	if state == State.NIGHT:
		act_refresh -= delta
		if act_refresh <= 0.0:
			act_refresh = 0.15
			_refresh_actions()

	_tutorial_tick(delta)
	if final_night:
		_final_tick(delta)
		if state == State.ENDING:
			return

	if force_end or st.night_t >= st.night_len:
		if final_night:
			_ending("A_late")
			return
		_end_shift()


func _final_tick(delta: float) -> void:
	# ostatnia noc: zmiennik puka, potem wchodzi sam
	relief_t += delta
	match relief_stage:
		0:
			if relief_t >= RELIEF_ARRIVE:
				relief_stage = 1
				relief_t = 0.0
				st.relief_room = Station.R_HALL
				st.relief_door = true
				knock_left = 3
				knock_t = 0.0
				_say("Ktoś puka do drzwi stacji.")
				_hint("final", "Zdecyduj: zostaw światło w pokoju RADIO albo zniszcz nadajnik na DACHU.")
		1:
			if int((relief_t - delta) / 9.0) != int(relief_t / 9.0):
				knock_left = 3
				knock_t = 0.0
			if relief_t > 25.0 and relief_t - delta <= 25.0:
				_say("Puka znowu. Spokojnie, jakby wiedział, że otworzysz.")
			if relief_t > 48.0 and relief_t - delta <= 48.0:
				_say("Klamka się porusza.")
			if relief_t >= RELIEF_KNOCK:
				relief_stage = 2
				relief_t = 0.0
				st.relief_door = false
				_on_thud()
				_say("Drzwi się otwierają. Zmiennik wchodzi do środka.")
		2:
			if relief_t >= RELIEF_STEP:
				relief_stage = 3
				relief_t = 0.0
				st.relief_room = Station.R_RADIO
		3:
			if relief_t >= 2.0:
				_ending("A_late")


func _ending(kind: String) -> void:
	ending_kind = kind
	end_t = 0.0
	enc_on = false
	st.flags["ended"] = "B" if kind == "B" else "A"
	_plog("ZAKONCZENIE: " + kind)
	if kind != "B" and voice_ok:
		_make_numbers(end_sig)
		end_sig.v_idx = 0
		end_sig.v_off = 0.35
		end_sig.v_lpa = 1.0 - exp(-TAU * 1800.0 / MIX_RATE)
	_save_game()
	_set_state(State.ENDING)


func _ending_lines() -> Array[String]:
	match ending_kind:
		"B":
			return ENDING_B
		"A_late":
			return ENDING_A_LATE
	return ENDING_A


func _plog(text: String) -> void:
	var f: FileAccess
	if FileAccess.file_exists(LOG_PATH):
		f = FileAccess.open(LOG_PATH, FileAccess.READ_WRITE)
	else:
		f = FileAccess.open(LOG_PATH, FileAccess.WRITE)
	if f == null:
		return
	f.seek_end()
	f.store_line("%s  noc %2d  %6.1fs  %s" % [Time.get_time_string_from_system(), shift_no, st.night_t, text])
	f.close()


func _tut(step: int) -> void:
	tut = step
	_plog("samouczek: krok %d" % step)


func _hint(id: String, text: String) -> void:
	# podpowiedz pokazywana raz na cala gre
	if st.flags.has("h_" + id):
		return
	st.flags["h_" + id] = true
	hint_text = text
	hint_t = 12.0
	_plog("podpowiedz: " + id)


func _tutorial_tick(delta: float) -> void:
	hint_t = maxf(hint_t - delta, 0.0)
	match tut:
		1:
			if best_strength > 0.0:
				_tut(2)
		2:
			if best_strength >= LOCK_THRESHOLD:
				_tut(3)
		3:
			if shift_count >= 1:
				_tut(4)
		4:
			if shift_count >= 3:
				_tut(5)

	if not st.power:
		_hint("gen", "Brak zasilania. Generator stoi w PIWNICY: wstań od konsoli (Esc) i kliknij piwnicę.")
	elif not st.antenna_ok:
		_hint("ant", "Antena siadła. Naprawisz ją na DACHU: Esc, potem kliknij dach.")
	if band == 2 and state == State.SHIFT:
		_hint("dead", "Widmo kłamie: pokazuje przynęty. Prawdziwych sygnałów nie widać. Słuchaj, kiedy szum cichnie.")
	if st.pres_room >= 0 and not enc_on:
		_hint("pres", "Coś jest w stacji. Zerknij na miniaturę w rogu. Możesz tam pójść albo to zignorować.")

	if not lock_logged and best_strength >= LOCK_THRESHOLD:
		lock_logged = true
		_plog("pierwsze zlapanie sygnalu tej nocy")


func _current_hint() -> String:
	if enc_on or state == State.ENDING:
		return ""
	if hint_t > 0.0:
		return hint_text
	match tut:
		0:
			if state == State.NIGHT:
				return "Naciśnij E, żeby usiąść do konsoli."
		1, 2, 3, 4:
			if state == State.NIGHT and time_left <= 0.0:
				return "Nasłuch skończony. Kliknij SYPIALNIĘ i połóż się spać."
			if state == State.NIGHT:
				return "Wróć do konsoli: kliknij RADIO, potem E."
			if tut == 1:
				return "Kliknij w pasmo tam, gdzie słupki rosną w górkę."
			if tut == 2:
				return "Dostrój dokładniej: kółko myszy albo A / D. Żółty pasek ma przejść za kreskę."
			if tut == 3:
				return "Trzymaj. Dekoder zbiera dane."
			return "Dobrze. Szukaj kolejnych górek. Sygnały złapane jeden po drugim dają serię."
		5:
			if state == State.NIGHT and time_left <= 0.0:
				return "Nasłuch skończony. Kliknij SYPIALNIĘ i połóż się spać."
		6:
			if state == State.STATION:
				return "Wydaj dane na ulepszenie. Potem zacznij następną noc."
	return ""


func _draw_hint() -> void:
	var text := _current_hint()
	if text == "":
		return
	var y := 102.0
	if state == State.NIGHT:
		y = 640.0
	elif state == State.STATION:
		y = 278.0
	var size_px := int(21 * font_k)
	var w := font.get_string_size("> " + text, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px).x
	var x := (SCREEN.x - w) * 0.5
	draw_rect(Rect2(x - 14.0, y - size_px + 2.0, w + 28.0, size_px + 8.0), Color(0.0, 0.0, 0.0, 0.8))
	var pulse := 0.75 + 0.25 * sin(Time.get_ticks_msec() * 0.006)
	draw_string(font, Vector2(x, y), "> " + text, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px, Color(C_HOT, pulse))


func _say(text: String) -> void:
	msg_text = text
	msg_t = 9.0
	_plog("komunikat: " + text)
	_log("... %s" % text if not text.begins_with("...") else text)


func _leave_console() -> void:
	dragging = false
	_plog("wstaje od konsoli (nasluch zostalo %.0fs, dane %d)" % [maxf(time_left, 0.0), shift_data])
	_set_state(State.NIGHT)


func _refresh_actions() -> void:
	var acts := st.actions()
	for i in btn_act.size():
		var b := btn_act[i]
		if i < acts.size() and st.act_id == "" and not enc_on:
			var lab := String(acts[i]["label"])
			if String(acts[i]["id"]) == "sleep" and sleep_armed:
				lab = "Na pewno? Kliknij ponownie"
			b.text = lab
			b.disabled = not bool(acts[i]["on"])
			b.visible = true
			act_ids[i] = String(acts[i]["id"])
		else:
			b.visible = false
			act_ids[i] = ""


func _on_act_pressed(i: int) -> void:
	if state == State.NIGHT and act_ids[i] != "":
		_do_action(act_ids[i])


func _do_action(id: String) -> void:
	match id:
		"console":
			if st.op_room == Station.R_RADIO and not st.is_moving() and st.power and time_left > 0.0:
				_plog("siada do konsoli")
				if tut == 0:
					_tut(1)
				_set_state(State.SHIFT)
		"sleep":
			if not sleep_armed:
				sleep_armed = true
			else:
				_end_shift()
		_:
			st.start_action(id)
	act_refresh = 0.0


func _enc_start() -> void:
	enc_on = true
	enc_dial = 0.5
	enc_clock = randf() * 10.0
	enc_freq = 0.5
	# w pasmie glebokim co drugie spotkanie jest odwrocone: to ono szuka ciebie
	enc_mode = 1 if (band == 1 and randf() < 0.5) else 0
	if band == 2:
		enc_mode = 2 if randf() < 0.6 else randi_range(0, 1)
	if enc_mode == 1:
		enc_freq = 0.08 if randf() < 0.5 else 0.92
		enc_lunge_cd = randf_range(2.0, 3.0)
		enc_lunge_t = 0.0
		if not st.flags.has("enc2_seen"):
			st.flags["enc2_seen"] = true
			_say("Tym razem to ono stroi się do ciebie. Nie daj się namierzyć.")
	enc_prog = 0.0
	enc_left = ENC_TIME
	enc_strength = 0.0
	if enc_mode == 2:
		enc_left = ENC3_TIME
		enc_fake_prog = 0.0
		enc_fake_t = randf_range(0.4, 1.2)
		enc_fake_env = 0.0
		enc_strength2 = 0.0
		enc_ph1 = randf() * TAU
		enc_ph2 = enc_ph1 + PI + randf_range(-0.6, 0.6)
		enc_sig.v_mix = 1.0
		if not st.flags.has("enc3_seen"):
			st.flags["enc3_seen"] = true
			_say("Dwa sygnały. Jeden z nich to ty. Twój bije w rytm serca.")
	else:
		enc_sig.v_mix = 0.55
	sleep_armed = false
	act_refresh = 0.0
	_blip(70.0, 0.6)
	_plog("SPOTKANIE start w: %s" % Station.NAMES[st.op_room])
	if not st.flags.has("enc_seen"):
		st.flags["enc_seen"] = true
		_say("Podręczny odbiornik łapie coś bardzo blisko. Dostrój się do tego, zanim ono dostroi się do ciebie.")


func _enc_input(delta: float) -> void:
	var dir := 0.0
	if Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT):
		dir -= 1.0
	if Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT):
		dir += 1.0
	enc_dial = clampf(enc_dial + dir * ENC_KEY_SPEED * delta, 0.0, 1.0)
	if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		var mp := get_local_mouse_position()
		if ENC_PANEL.grow(24.0).has_point(mp):
			var want := clampf((mp.x - ENC_PANEL.position.x) / ENC_PANEL.size.x, 0.0, 1.0)
			enc_dial = move_toward(enc_dial, want, ENC_MOUSE_SPEED * delta)


func _enc_tick_silence(delta: float) -> void:
	# sygnal goni wskaznik; co chwile ostrzega (zolknie) i skacze
	var chase := ENC2_CHASE + ENC2_CHASE_PER_FRAG * fragments_got.size()
	if enc_lunge_t > 0.0:
		enc_lunge_t -= delta
		enc_freq = clampf(enc_freq + enc_lunge_dir * ENC2_LUNGE * delta, 0.0, 1.0)
	else:
		enc_freq = move_toward(enc_freq, enc_dial, chase * delta)
		enc_lunge_cd -= delta
		if enc_lunge_cd <= 0.0:
			enc_lunge_cd = randf_range(2.2, 3.4)
			enc_lunge_t = ENC2_LUNGE_TIME
			enc_lunge_dir = 1.0 if enc_dial >= enc_freq else -1.0
			_blip(140.0, 0.2)

	_enc_input(delta)
	enc_strength = clampf(1.0 - absf(enc_dial - enc_freq) / ENC_WIDTH, 0.0, 1.0)
	if enc_strength >= LOCK_THRESHOLD:
		enc_prog += delta
	else:
		enc_prog = maxf(enc_prog - delta * 0.15, 0.0)
	enc_left -= delta
	if enc_prog >= ENC2_CAUGHT:
		_enc_end(false)
	elif enc_left <= 0.0:
		_enc_end(true)


func _hb_env(t: float) -> float:
	var b1 := exp(-t * 12.0)
	var b2 := exp(-maxf(t - 0.24, 0.0) * 12.0) * (1.0 if t > 0.24 else 0.0)
	return clampf(b1 + 0.7 * b2, 0.0, 1.0)


func _enc_tick_swap(delta: float) -> void:
	# dwa sygnaly krazace wokol siebie; prawdziwy pulsuje w rytm serca, falszywy nieregularnie
	enc_clock += delta * ENC3_SPEED
	enc_freq = clampf(0.5 + 0.32 * sin(enc_clock * 2.2 + enc_ph1), 0.04, 0.96)
	enc_freq2 = clampf(0.5 + 0.32 * sin(enc_clock * 1.7 + enc_ph2), 0.04, 0.96)
	enc_fake_t -= delta
	if enc_fake_t <= 0.0:
		enc_fake_t = randf_range(0.45, 1.6)
		enc_fake_env = 1.0
	enc_fake_env *= exp(-delta * 7.0)

	_enc_input(delta)
	enc_strength = clampf(1.0 - absf(enc_dial - enc_freq) / ENC_WIDTH, 0.0, 1.0)
	enc_strength2 = clampf(1.0 - absf(enc_dial - enc_freq2) / ENC_WIDTH, 0.0, 1.0)
	if enc_strength >= LOCK_THRESHOLD and enc_strength >= enc_strength2:
		enc_prog += delta * enc_strength
	elif enc_strength2 >= LOCK_THRESHOLD:
		enc_fake_prog += delta
	else:
		enc_prog = maxf(enc_prog - delta * 0.2, 0.0)
	enc_left -= delta
	if enc_prog >= ENC3_NEED:
		_enc_end(true)
	elif enc_fake_prog >= ENC3_FAKE or enc_left <= 0.0:
		_enc_end(false)


func _enc_tick(delta: float) -> void:
	if enc_mode == 1:
		_enc_tick_silence(delta)
		return
	if enc_mode == 2:
		_enc_tick_swap(delta)
		return
	# cel plywa tym szybciej, im wiecej fragmentow odebrano
	var speed := minf(ENC_BASE_SPEED + ENC_SPEED_PER_FRAG * fragments_got.size(), ENC_MAX_SPEED)
	if enc_strength >= LOCK_THRESHOLD:
		speed *= ENC_HOLD_SLOW
	enc_clock += delta * speed
	enc_freq = 0.5 + 0.33 * sin(enc_clock * 1.3) + 0.05 * sin(enc_clock * 3.1 + 1.0)

	var dir := 0.0
	if Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT):
		dir -= 1.0
	if Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT):
		dir += 1.0
	enc_dial = clampf(enc_dial + dir * ENC_KEY_SPEED * delta, 0.0, 1.0)
	if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		var mp := get_local_mouse_position()
		if ENC_PANEL.grow(24.0).has_point(mp):
			# mysz nie teleportuje wskaznika: ciagnie go z ograniczona predkoscia
			var want := clampf((mp.x - ENC_PANEL.position.x) / ENC_PANEL.size.x, 0.0, 1.0)
			enc_dial = move_toward(enc_dial, want, ENC_MOUSE_SPEED * delta)

	enc_strength = clampf(1.0 - absf(enc_dial - enc_freq) / ENC_WIDTH, 0.0, 1.0)
	if enc_strength >= LOCK_THRESHOLD:
		enc_prog += delta * enc_strength
	else:
		enc_prog = maxf(enc_prog - delta * 0.25, 0.0)
	enc_left -= delta

	if enc_prog >= ENC_NEED:
		_enc_end(true)
	elif enc_left <= 0.0:
		_enc_end(false)


func _enc_end(success: bool) -> void:
	enc_on = false
	_plog("SPOTKANIE koniec: %s tryb=%s (zostalo %.1fs)" % ["WYGRANE" if success else "przegrane", ["strojenie", "cisza", "zamiana"][enc_mode], maxf(enc_left, 0.0)])
	st.resolve_presence(success)
	if success:
		var n := int(st.flags.get("whispers", 0))
		st.flags["whispers"] = n + 1
		@warning_ignore("integer_division")
		var gain := maxi(50, shift_data * 10 / 100)
		shift_data += gain
		_blip(330.0, 0.5)
		_say("Szept: \"%s\"  (+%d)" % [WHISPERS[n % WHISPERS.size()], gain])
		_save_game()
	else:
		flash_t = 0.6
		_blip(55.0, 0.9)
		_say("Przeszło przez ciebie. Zegar pokazuje dwadzieścia minut później. Ono nadal tu jest.")
	act_refresh = 0.0


func _on_thud() -> void:
	_blip(90.0, 0.5)
	dim_kick = 1.0   # swiatla mrugaja


func _on_penalty() -> void:
	# kazde kolejne dojscie do konsoli tej samej nocy boli bardziej; trzecie konczy noc
	penalties += 1
	flash_t = 0.9
	_blip(55.0, 0.9)
	if penalties >= 3:
		var all := shift_data
		shift_data = 0
		force_end = true
		_say("Budzisz się rano przy konsoli. Nie pamiętasz nocy. Taśmy są czyste. (-%d)" % all)
		return
	@warning_ignore("integer_division")
	var lost := shift_data * ((3 if penalties == 1 else 5) - levels[U_SHIELD]) / 10
	shift_data -= lost
	if penalties == 1:
		_say("Coś siedziało przy konsoli. Część zapisów jest nieczytelna. (-%d)" % lost)
	else:
		_say("Znowu tu było. Połowa taśm jest pusta. Trzeci raz nie skończy się na taśmach. (-%d)" % lost)


func dread() -> float:
	# 0 = spokoj, 1 = stacja jest juz bardziej ich niz twoja
	if shift_no < SCARE_FROM_NIGHT:
		return 0.0
	return clampf((fragments_got.size() + (shift_no - 2) * 0.5) / 12.0, 0.1, 1.0)


func _scare_tick(delta: float) -> void:
	if knock_left > 0:
		knock_t -= delta
		if knock_t <= 0.0:
			knock_left -= 1
			knock_t = 0.38
			_blip(75.0, 0.22)

	if scare_kind != "":
		scare_t -= delta
		match scare_kind:
			"ghost_dial":
				if state == State.SHIFT:
					dial = clampf(dial + scare_dir * 0.035 * delta, 0.0, 1.0)
			"false_alarm":
				if not st.is_moving() and st.op_room == st.fake_room:
					scare_t = 0.0
					_say("Nic tu nie ma. Miniatura pokazywała co innego.")
		if scare_t <= 0.0:
			_scare_end()

	var d := dread()
	if d <= 0.0 or enc_on or scare_kind != "":
		return
	scare_cd -= delta * (0.5 + d)
	if scare_cd <= 0.0:
		scare_cd = randf_range(SCARE_GAP_MIN, SCARE_GAP_MAX)
		var pool: Array[String] = ["knock", "label"]
		if state == State.SHIFT and st.power and time_left > 0.0:
			pool = ["ghost_log", "knock", "readout", "spike", "ghost_dial", "second_dot"]
			if d >= 0.3 and st.pres_room < 0:
				pool.append("false_alarm")
		_scare_start(pool.pick_random())


func _scare_start(kind: String) -> void:
	scare_kind = kind
	_plog("straszak: " + kind)
	match kind:
		"ghost_log":
			_log("... " + GHOST_LINES.pick_random())
			if randf() < 0.4:
				_whisper(["sluchamy", "operator", "nie_odpowiadaj"].pick_random())
			scare_kind = ""
		"knock":
			knock_left = 3
			knock_t = 0.0
			scare_kind = ""
		"readout":
			scare_text = READOUT_WORDS.pick_random()
			if scare_text == "SŁUCHAMY":
				_whisper("sluchamy")
			elif scare_text == "K-7":
				_whisper("k7")
			scare_t = 1.3
			glitch_kick = 0.5
		"spike":
			scare_t = 2.2
			glitch_kick = 0.3
		"ghost_dial":
			scare_dir = 1.0 if randf() < 0.5 else -1.0
			scare_t = 1.6
		"second_dot":
			st.ghost_dot = true
			scare_t = 2.5
		"false_alarm":
			var rooms: Array[int] = [Station.R_STORE, Station.R_BASE, Station.R_HALL, Station.R_BED]
			st.fake_room = rooms.pick_random()
			scare_t = 8.0
			_on_thud()
		"label":
			var r := randi_range(1, 5)
			st.label_room = r
			st.label_text = ROOM_WORDS[r]
			scare_t = 3.0


func _scare_end() -> void:
	scare_kind = ""
	st.fake_room = -1
	st.ghost_dot = false
	st.label_room = -1


func _on_action_done(id: String) -> void:
	match id:
		"drawer":
			if levels[U_ANOM] < int(UPS[U_ANOM]["max"]):
				levels[U_ANOM] += 1
			_say("Zeszyt poprzedniego operatora. Częstotliwości, daty i twoje imię na marginesie. (Analizator +1)")
		"window":
			_say("Za oknem ciemno. W szybie odbija się pokój. I ktoś, kto stoi za tobą.")
			st.spawn_presence(Station.R_HALL)
		"count":
			shift_data += 500
			_say("Trzy anteny zamontowałeś sam. Na maszcie są cztery. (+500)")
		"shelves":
			shift_data += 150
			_say("Taśmy z nasłuchu. Ostatnia jest opisana jutrzejszą datą. (+150)")
		"tape":
			var n := int(st.flags.get("tape_n", 0))
			if n < TAPES.size():
				st.flags["tape_n"] = n + 1
				st.flags["tape_night"] = shift_no
				_say(TAPES[n])
				msg_t = 14.0
				_whisper("sluchamy" if n == TAPES.size() - 1 else "operator")
				if n < TAPES.size() - 1 and randf() < 0.5:
					st.spawn_presence(Station.R_HALL)
		"end_light":
			_ending("A")
			return
		"end_destroy":
			_ending("B")
			return
	_save_game()
	act_refresh = 0.0


func _night_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
		var r := st.room_at(get_local_mouse_position() - ST_POS)
		if r >= 0:
			sleep_armed = false
			st.go_to(r)
			act_refresh = 0.0
		return
	var ek := event as InputEventKey
	if ek != null and ek.pressed and not ek.echo and ek.physical_keycode == KEY_E:
		_do_action("console")
	if ek != null and ek.pressed and not ek.echo and ek.physical_keycode == KEY_M:
		_toggle_music_source()


func _clock() -> String:
	var mins := 22 * 60 + int(st.night_t / st.night_len * 480.0)
	@warning_ignore("integer_division")
	return "%02d:%02d" % [(mins / 60) % 24, mins % 60]


func _input(event: InputEvent) -> void:
	var mk := event as InputEventKey
	if mk != null and mk.pressed and not mk.echo and mk.physical_keycode == KEY_M and state != State.SHIFT and state != State.NIGHT:
		_toggle_music_source()
		return
	if state == State.LOG:
		var lb := event as InputEventMouseButton
		if lb != null and lb.pressed:
			if lb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
				log_scroll = clampf(log_scroll + 40.0, 0.0, maxf(log_total_h - 530.0, 0.0))
			elif lb.button_index == MOUSE_BUTTON_WHEEL_UP:
				log_scroll = maxf(log_scroll - 40.0, 0.0)
		var lk := event as InputEventKey
		if lk != null and lk.pressed and not lk.echo and lk.physical_keycode == KEY_ESCAPE:
			_close_log()
		return
	if state == State.NIGHT:
		_night_input(event)
		return
	if state != State.SHIFT:
		return
	var key := event as InputEventKey
	if key != null and key.pressed and not key.echo and key.physical_keycode == KEY_M:
		_toggle_music_source()
		return
	if key != null and key.pressed and not key.echo and (key.physical_keycode == KEY_ESCAPE or key.physical_keycode == KEY_TAB):
		_leave_console()
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed and Rect2(MINI_POS, Station.SIZE * MINI_K).grow(8.0).has_point(get_local_mouse_position()):
				_leave_console()
			elif mb.pressed and BAND.grow(20.0).has_point(get_local_mouse_position()):
				dragging = true
				_dial_from_mouse()
			elif not mb.pressed:
				dragging = false
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			dial = clampf(dial + WHEEL_STEP, 0.0, 1.0)
			manual_t = 0.0
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			dial = clampf(dial - WHEEL_STEP, 0.0, 1.0)
			manual_t = 0.0
	elif event is InputEventMouseMotion and dragging:
		_dial_from_mouse()
	elif event is InputEventKey:
		var ek := event as InputEventKey
		if ek.pressed and not ek.echo and ek.physical_keycode == KEY_SPACE:
			if levels[U_SCAN] > 0 and scan_cd <= 0.0:
				_scan_jump()


func _dial_from_mouse() -> void:
	var mx := get_local_mouse_position().x
	dial = clampf((mx - BAND.position.x) / BAND.size.x, 0.0, 1.0)
	manual_t = 0.0


# ---------------------------------------------------------------- dzwiek

func _load_voice() -> void:
	# nagrania musza byc importowane bez kompresji (pliki .import obok .wav), inaczej nie da sie czytac probek
	for key in VOICE_FILES:
		var path: String = VOICE_DIR + String(VOICE_FILES[key]) + ".wav"
		if not ResourceLoader.exists(path):
			continue
		var w := load(path) as AudioStreamWAV
		if w == null or w.format != AudioStreamWAV.FORMAT_16_BITS or w.stereo:
			push_warning("Glos: %s nie jest 16-bit mono bez kompresji, pomijam" % path)
			continue
		var d := w.data
		var cnt := d.size() / 2
		var out := PackedFloat32Array()
		out.resize(cnt)
		for i in cnt:
			out[i] = d.decode_s16(i * 2) / 32768.0
		voice[key] = out
	voice_ok = voice.size() == VOICE_FILES.size()
	for key in VOICE_EXTRA:
		var path2: String = VOICE_EXTRA_DIR + key + ".wav"
		if not ResourceLoader.exists(path2):
			continue
		var w2 := load(path2) as AudioStreamWAV
		if w2 == null or w2.format != AudioStreamWAV.FORMAT_16_BITS or w2.stereo:
			continue
		var d2 := w2.data
		var out2 := PackedFloat32Array()
		out2.resize(d2.size() / 2)
		for i in out2.size():
			out2[i] = d2.decode_s16(i * 2) / 32768.0
		voice[key] = out2
	if not voice.is_empty() and not voice_ok:
		push_warning("Glos: wczytano %d z %d nagran, stacja numeryczna zostaje przy tonach" % [voice.size(), VOICE_FILES.size()])


func _make_numbers(s: Sig) -> void:
	# komunikat stacji numerycznej: dwie grupy po trzy cyfry, powtorzone
	var g1 := ""
	var g2 := ""
	for i in 3:
		g1 += str(randi() % 10)
		g2 += str(randi() % 10)
	var seq: Array[String] = ["uwaga", "_", "grupa"]
	for c in g1:
		seq.append(c)
	seq.append_array(["_", "grupa"])
	for c in g2:
		seq.append(c)
	seq.append_array(["_", "powtarzam", "_", "grupa"])
	for c in g1:
		seq.append(c)
	seq.append_array(["_", "grupa"])
	for c in g2:
		seq.append(c)
	seq.append_array(["_", "koniec", "__", "__"])
	s.vseq = seq
	s.v_idx = randi() % seq.size()   # wpadasz w srodek nadawania
	s.digits = "%s %s" % [g1, g2]


func _whisper(word: String) -> void:
	if not voice_ok or not voice.has(word):
		return
	os_sig.vseq = [word, "__"]
	os_sig.v_idx = 0
	os_sig.v_pos = 0.0
	os_sig.v_gap = 0.0
	os_sig.v_rate = 0.6
	os_sig.v_off = 0.4
	os_sig.v_lpa = 1.0 - exp(-TAU * 1400.0 / MIX_RATE)


func _voice_sample(s: Sig) -> float:
	# kolejna probka komunikatu; tokeny "_" i "__" to pauzy
	if s.v_gap > 0.0:
		s.v_gap -= 1.0 / MIX_RATE
		return 0.0
	var tok := s.vseq[s.v_idx]
	if tok == "_" or tok == "__":
		s.v_gap = VOICE_PAUSE if tok == "_" else VOICE_LONG
		s.v_idx = (s.v_idx + 1) % s.vseq.size()
		return 0.0
	if not voice.has(tok):
		s.v_idx = (s.v_idx + 1) % s.vseq.size()
		return 0.0
	var clip: PackedFloat32Array = voice[tok]
	var i0 := int(s.v_pos)
	if i0 >= clip.size() - 1:
		s.v_pos = 0.0
		s.v_gap = VOICE_WORD_GAP
		s.v_idx = (s.v_idx + 1) % s.vseq.size()
		return 0.0
	var fr := s.v_pos - i0
	var x := lerpf(clip[i0], clip[i0 + 1], fr)
	s.v_pos += s.v_rate
	# filtr radiowy: obciete basy i gora, przester, a przy rozstrojeniu "kaczy" pogłos modulacji
	s.v_hp = 0.9 * (s.v_hp + x - s.v_hpx)
	s.v_hpx = x
	s.v_lp1 += s.v_lpa * (s.v_hp - s.v_lp1)
	s.v_lp2 += s.v_lpa * (s.v_lp1 - s.v_lp2)
	var y := tanh(s.v_lp2 * RADIO_DRIVE) / tanh(RADIO_DRIVE)
	var k := clampf(s.v_off, 0.0, 1.0)
	if k > 0.02:
		s.v_rm += TAU * (40.0 + 160.0 * k) / MIX_RATE
		if s.v_rm > TAU:
			s.v_rm -= TAU
		y = lerpf(y, y * cos(s.v_rm), k)
	return y


func _blip(freq: float, length: float) -> void:
	blip_freq = freq
	blip_len = length
	blip_left = length
	blip_phase = 0.0


func _fill_audio() -> void:
	if playback == null:
		return
	var n := playback.get_frames_available()
	if n <= 0:
		return
	var buf := PackedVector2Array()
	buf.resize(n)

	var active := state == State.SHIFT and st.power and time_left > 0.0
	var storm := active and event_kind == Ev.STORM
	var noise_amp := 0.02
	var hum_on := (state == State.SHIFT or state == State.NIGHT) and st.power
	var hum_inc := TAU * 100.0 / MIX_RATE
	var enc := enc_on and state == State.NIGHT
	var noise_mix := 0.45
	var near: Array[Sig] = []
	if active:
		noise_amp = 0.16 * (1.0 - 0.8 * best_strength)
		if not st.antenna_ok:
			noise_amp *= 1.6
		if band == 1:
			# pasmo glebokie: ciemniejszy, nizszy szum
			noise_mix = 0.12
			noise_amp *= 1.9
		elif band == 2:
			# martwe pasmo: szum cichnie tylko przy prawdziwym sygnale, nigdy przy przynecie
			var rs := 0.0
			for s in signals:
				if not s.bait:
					rs = maxf(rs, _strength(s))
			noise_amp = 0.2 * (1.0 - 0.85 * rs) * (1.0 - 0.12 * levels[U_PHONES])
			noise_mix = 0.3
		if storm:
			noise_amp = minf(noise_amp * 1.7 + 0.04, 0.34)
		var phones := 1.0 + (0.35 * levels[U_PHONES] if band == 2 else 0.0)
		for s in signals:
			if s.bait:
				continue   # przyneta nie wydaje dzwieku
			var off := (dial - s.freq) / (s.width * antenna_mult())
			var reach := (8.0 if s.anomaly else 4.0) * phones
			if absf(off) < reach:
				# rozstrojenie zmienia wysokosc tonu, jak w prawdziwym odbiorniku
				var bend := 60.0 if s.anomaly else 350.0
				s.cur_inc = TAU * absf(s.tone + off * bend) / MIX_RATE
				s.cur_amp = 0.24 * pow(1.0 - absf(off) / reach, 1.5)
				s.v_off = absf(off)
				s.v_lpa = 1.0 - exp(-TAU * lerpf(RADIO_LP_TUNED, RADIO_LP_OFF, clampf(absf(off) / 2.0, 0.0, 1.0)) / MIX_RATE)
				near.append(s)

	if enc:
		# spotkanie: podreczny odbiornik gra to samo dudnienie co anomalia
		noise_amp = 0.12 * (1.0 - 0.8 * enc_strength)
		var eoff := (enc_dial - enc_freq) / ENC_WIDTH
		if absf(eoff) < 8.0:
			enc_sig.cur_inc = TAU * absf(enc_sig.tone + eoff * 25.0) / MIX_RATE
			enc_sig.cur_amp = 0.3 * pow(1.0 - absf(eoff) / 8.0, 1.5)
			enc_sig.v_off = absf(eoff)
			enc_sig.v_lpa = 1.0 - exp(-TAU * lerpf(RADIO_LP_TUNED, RADIO_LP_OFF, clampf(absf(eoff) / 2.0, 0.0, 1.0)) / MIX_RATE)
			near.append(enc_sig)
		if enc_mode == 2:
			noise_amp = 0.12 * (1.0 - 0.8 * maxf(enc_strength, enc_strength2))
			var foff := (enc_dial - enc_freq2) / ENC_WIDTH
			if absf(foff) < 8.0:
				enc_fake.cur_inc = TAU * absf(enc_fake.tone + foff * 25.0) / MIX_RATE
				enc_fake.cur_amp = 0.3 * pow(1.0 - absf(foff) / 8.0, 1.5) * (0.3 + 0.7 * enc_fake_env)
				near.append(enc_fake)
	var heart := enc and enc_mode == 2
	var ending_voice := state == State.ENDING and ending_kind != "B" and not end_sig.vseq.is_empty()
	if state == State.ENDING:
		noise_amp = 0.03 if ending_kind != "B" else 0.05 * maxf(0.0, 1.0 - end_t / 20.0)
		hum_on = ending_kind != "B"
	var whisper_on := not os_sig.vseq.is_empty()

	var step := 1.0 / MIX_RATE
	var blip_inc := TAU * blip_freq / MIX_RATE
	for i in n:
		lp = lerpf(lp, randf() * 2.0 - 1.0, noise_mix)
		var v := lp * noise_amp
		if hum_on:
			# buczenie generatora: gdy zgasnie, robi sie slyszalnie ciszej
			hum_phase += hum_inc
			if hum_phase > TAU:
				hum_phase -= TAU
			v += sin(hum_phase) * 0.014 + sin(hum_phase * 2.0) * 0.007
		if storm and randf() < 0.0015:
			v += randf_range(-0.35, 0.35)
		if heart:
			# bicie serca: ten sam zegar co pulsowanie prawdziwego sygnalu na ekranie
			hb_clock = fmod(hb_clock + step, HB_PERIOD)
			hb_ph = fmod(hb_ph + TAU * 50.0 * step, TAU)
			v += sin(hb_ph) * _hb_env(hb_clock) * 0.3
		if ending_voice:
			v += _voice_sample(end_sig) * 0.3
		if whisper_on:
			v += _voice_sample(os_sig) * 0.22
			if os_sig.v_idx > 0:
				os_sig.vseq.clear()
				whisper_on = false
		for s in near:
			if not s.vseq.is_empty():
				v += _voice_sample(s) * s.cur_amp * VOICE_GAIN
				if s.v_mix >= 1.0:
					continue
			var gate := float(s.pattern[int(t_audio / s.unit) % s.pattern.size()])
			s.env = lerpf(s.env, gate, 0.004 if s.anomaly else 0.02)
			s.phase += s.cur_inc
			if s.phase > TAU:
				s.phase -= TAU
			if s.anomaly:
				# drugi, lekko rozstrojony ton daje nieprzyjemne dudnienie
				s.phase2 += s.cur_inc * 1.503
				if s.phase2 > TAU:
					s.phase2 -= TAU
				v += (sin(s.phase) + 0.6 * sin(s.phase2)) * s.env * s.cur_amp * (1.0 if s.vseq.is_empty() else s.v_mix)
			else:
				v += sin(s.phase) * s.env * s.cur_amp
		if blip_left > 0.0:
			blip_phase += blip_inc
			v += sin(blip_phase) * 0.14 * (blip_left / blip_len)
			blip_left -= step
		t_audio += step
		buf[i] = Vector2(v, v)
	if t_audio > 3600.0:
		t_audio -= 3600.0
	playback.push_buffer(buf)


# ---------------------------------------------------------------- rysowanie

func _regen_bars() -> void:
	for i in BARS:
		noise_bars[i] = randf()


func _mhz(f: float) -> String:
	if band == 2:
		return "--.--- ?Hz"
	if band == 1:
		return "%.1f kHz" % lerpf(3.0, 300.0, f)
	return "%.3f MHz" % lerpf(3.0, 30.0, f)


func _text(pos: Vector2, s: String, sz: int, col: Color, align := HORIZONTAL_ALIGNMENT_LEFT, w := -1.0) -> void:
	# przygaszony kolor jest dobry dla ramek, ale tekst w nim ginie pod liniami kineskopu
	if col == pd or col == C_DIM or col == C_DIM_DEEP or col == C_DIM_DEAD:
		col = col.lerp(pm, 0.5)
	draw_string(font, pos, s, align, w, int(sz * font_k), col)


func _draw() -> void:
	var bg := C_BG
	if state != State.TITLE:
		bg = [C_BG, C_BG_DEEP, C_BG_DEAD][clampi(band, 0, 2)]
	if state == State.ENDING:
		bg = Color(0.0, 0.0, 0.0)
	draw_rect(Rect2(Vector2.ZERO, SCREEN), bg)
	match state:
		State.TITLE:
			_draw_title()
		State.SHIFT:
			_draw_shift()
		State.STATION:
			_draw_station()
		State.NIGHT:
			_draw_night()
		State.ENDING:
			_draw_ending()
		State.LOG:
			_draw_log()
	_draw_hint()
	if mus_note_t > 0.0:
		_text(Vector2(0, 30), mus_note, 16, Color(C_HOT, minf(mus_note_t, 1.0)), HORIZONTAL_ALIGNMENT_RIGHT, SCREEN.x - 30.0)
	if flash_t > 0.0 and (state == State.SHIFT or state == State.NIGHT):
		draw_rect(Rect2(Vector2.ZERO, SCREEN), Color(0.85, 0.75, 1.0, minf(flash_t, 0.8)))
	if state == State.TITLE or state == State.STATION:
		_text(Vector2(90, 672), "Głośność", 18, C_DIM)
		_text(Vector2(420, 672), "%d%%" % roundi(volume * 100.0), 18, C_DIM)
		_text(Vector2(90, 634), "Muzyka", 18, C_DIM)
		_text(Vector2(420, 634), "%d%%" % roundi(music_volume * 100.0), 18, C_DIM)


func _draw_title() -> void:
	_text(Vector2(0, 250), "NASŁUCH", 96, C_MAIN, HORIZONTAL_ALIGNMENT_CENTER, SCREEN.x)
	_text(Vector2(0, 310), "prototyp 0.14", 22, C_DIM, HORIZONTAL_ALIGNMENT_CENTER, SCREEN.x)
	_text(Vector2(0, 400), "Nocna zmiana na odludnej stacji nasłuchowej.", 22, C_MAIN, HORIZONTAL_ALIGNMENT_CENTER, SCREEN.x)
	_text(Vector2(0, 436), "Słuchaj uważnie.", 22, C_MAIN, HORIZONTAL_ALIGNMENT_CENTER, SCREEN.x)
	if st.flags.has("ended"):
		var which := "zostawione światło" if String(st.flags["ended"]) == "A" else "zniszczony nadajnik"
		_text(Vector2(0, 540), "Ukończono po %d nocach. Zakończenie: %s. Dziękuję za nasłuch." % [shift_no, which], 18, C_DIM, HORIZONTAL_ALIGNMENT_CENTER, SCREEN.x)
	elif shift_no > 0:
		_text(Vector2(0, 540), "Zapisana gra: przetrwane noce: %d, dane: %d" % [shift_no, total_data], 18, C_DIM, HORIZONTAL_ALIGNMENT_CENTER, SCREEN.x)


func _draw_shift() -> void:
	var storm := event_kind == Ev.STORM

	# naglowek
	_text(Vector2(90, 70), "NOC %d   %s%s" % [shift_no, _clock(), ["", "   /  GŁĘBOKIE", "   /  MARTWE"][clampi(band, 0, 2)]], 28, pm)
	var t := maxi(int(ceil(time_left)), 0)
	var tcol := C_HOT if time_left < 10.0 else pm
	@warning_ignore("integer_division")
	_text(Vector2(0, 70), "%d:%02d" % [t / 60, t % 60], 40, tcol, HORIZONTAL_ALIGNMENT_CENTER, SCREEN.x)
	_text(Vector2(790, 70), "DANE: %d" % shift_data, 28, pm, HORIZONTAL_ALIGNMENT_RIGHT, 400)

	# czestotliwosc
	if scare_kind == "readout":
		_text(Vector2(0, 150), scare_text, 44, C_ODD, HORIZONTAL_ALIGNMENT_CENTER, SCREEN.x)
	elif band == 2:
		# odczyt czestotliwosci tez klamie: cyfry skacza
		var dg := ""
		for j in 5:
			dg += str(int(noise_bars[(j * 37 + int(dial * 200.0)) % BARS] * 10.0) % 10)
		_text(Vector2(0, 150), "%s.%s ?Hz" % [dg.substr(0, 2), dg.substr(2, 3)], 44, C_HOT, HORIZONTAL_ALIGNMENT_CENTER, SCREEN.x)
	else:
		_text(Vector2(0, 150), _mhz(dial), 44, C_HOT, HORIZONTAL_ALIGNMENT_CENTER, SCREEN.x)

	# widmo
	draw_rect(BAND, Color(0.0, 0.0, 0.0, 0.5))
	draw_rect(BAND, pd, false, 2.0)
	var bw := BAND.size.x / BARS
	var am := antenna_mult()
	var floor_h := 0.36 if storm else 0.16
	for i in BARS:
		var f := (i + 0.5) / BARS
		var h := noise_bars[i] * floor_h + 0.03
		var odd := 0.0
		var hot := 0.0
		var lure := 0.0
		for s in signals:
			if band == 2 and not s.bait:
				continue   # martwe pasmo: prawdziwych sygnalow nie widac
			var d := (f - s.freq) / (s.width * am * 1.3)
			var g := exp(-d * d)
			var peak := 0.6
			if s.bait:
				lure = maxf(lure, g)
			if s.anomaly:
				peak = 0.14 + 0.12 * levels[U_ANOM]
				odd = maxf(odd, g * float(levels[U_ANOM]) / 3.0)
			elif s.burst:
				peak = 0.85
				hot = maxf(hot, g)
			elif s.rare:
				peak = 0.38
			h += g * peak * (0.75 + 0.25 * noise_bars[(i + 7) % BARS])
		h = minf(h, 0.98)
		var px := BAND.position.x + i * bw
		var ph := h * BAND.size.y
		var bc := pm.lerp(pd, 1.0 - h).lerp(C_ODD, odd).lerp(C_HOT, hot)
		if lure > 0.3 and levels[U_BAITDET] >= 2:
			draw_rect(Rect2(px + 1.0, BAND.end.y - ph, bw - 2.0, ph), Color(C_ODD, 0.5), false, 1.0)
			continue
		if lure > 0.3 and levels[U_BAITDET] == 1 and noise_bars[(i * 3) % BARS] > 0.7:
			bc = C_ODD
		draw_rect(Rect2(px + 1.0, BAND.end.y - ph, bw - 2.0, ph), bc)

	# Namiernik: znacznik miejsca, w ktore zaraz skoczy przekaz
	if levels[U_TRACK] > 0:
		for s in signals:
			if s.hopper:
				var nx := BAND.position.x + s.next_freq * BAND.size.x
				var soon := clampf(1.0 - s.hop_t / 4.5, 0.2, 1.0)
				draw_line(Vector2(nx, BAND.position.y + 40.0), Vector2(nx, BAND.end.y), Color(C_HOT, 0.25 + 0.5 * soon), 1.0)
				draw_colored_polygon(PackedVector2Array([Vector2(nx - 6.0, BAND.position.y + 30.0), Vector2(nx + 6.0, BAND.position.y + 30.0), Vector2(nx, BAND.position.y + 40.0)]), Color(C_HOT, 0.3 + 0.6 * soon))

	# Lokator: biegnaca linia i znaczniki tam, gdzie naprawde cos nadaje
	if band == 2 and levels[U_LOCATOR] > 0:
		var ph_l := fmod(loc_t, LOC_PERIOD) / 1.2
		if ph_l <= 1.0:
			var lx2 := BAND.position.x + ph_l * BAND.size.x
			draw_line(Vector2(lx2, BAND.position.y), Vector2(lx2, BAND.end.y), Color(pm, 0.35), 2.0)
		for m in loc_marks:
			var mx := BAND.position.x + float(m[0]) * BAND.size.x
			var a := clampf(float(m[1]) / 2.0, 0.0, 1.0)
			draw_rect(Rect2(mx - 3.0, BAND.end.y - 26.0, 6.0, 22.0), Color(C_HOT, a))

	# straszak: cos stroi sie dokladnie tam, gdzie ty
	if scare_kind == "spike":
		var sx := BAND.position.x + dial * BAND.size.x
		var wob := 6.0 * sin(Time.get_ticks_msec() * 0.03)
		draw_rect(Rect2(sx - 5.0, BAND.position.y + 8.0 + wob, 10.0, BAND.size.y - 8.0 - wob), Color(C_ODD, 0.85))
		draw_rect(Rect2(sx - 16.0, BAND.position.y + 90.0, 8.0, BAND.size.y - 90.0), Color(C_ODD, 0.5))
		draw_rect(Rect2(sx + 8.0, BAND.position.y + 90.0, 8.0, BAND.size.y - 90.0), Color(C_ODD, 0.5))

	# znaczniki automatow
	for a in auto_targets:
		var ax := BAND.position.x + a.freq * BAND.size.x
		var frac_a := clampf(a.progress / a.need, 0.0, 1.0)
		draw_rect(Rect2(ax - 14.0, BAND.position.y + 6.0, 28.0, 5.0), pd)
		draw_rect(Rect2(ax - 14.0, BAND.position.y + 6.0, 28.0 * frac_a, 5.0), pm)
		_text(Vector2(ax - 30.0, BAND.position.y + 28.0), "auto", 13, pm, HORIZONTAL_ALIGNMENT_CENTER, 60)

	# wskaznik strojenia
	var dx := BAND.position.x + dial * BAND.size.x
	draw_line(Vector2(dx, BAND.position.y - 14.0), Vector2(dx, BAND.end.y + 14.0), C_HOT, 2.0)
	draw_colored_polygon(PackedVector2Array([
		Vector2(dx - 8.0, BAND.position.y - 24.0),
		Vector2(dx + 8.0, BAND.position.y - 24.0),
		Vector2(dx, BAND.position.y - 10.0)]), C_HOT)

	# skala
	for k in 10:
		var fx := BAND.position.x + BAND.size.x * k / 9.0
		draw_line(Vector2(fx, BAND.end.y), Vector2(fx, BAND.end.y + 8.0), pd, 2.0)
		var lab := lerpf(3.0, 300.0 if band == 1 else 30.0, k / 9.0)
		_text(Vector2(fx - 40.0, BAND.end.y + 30.0), "?" if band == 2 else "%d" % int(round(lab)), 16, pd, HORIZONTAL_ALIGNMENT_CENTER, 80)

	# sila sygnalu
	var m := Rect2(90, 490, 520, 26)
	var afc_on := levels[U_AFC] > 0 and best != null and best_strength >= LOCK_THRESHOLD and manual_t > 0.15
	_text(Vector2(90, 480), "SIŁA SYGNAŁU" + ("   [AFC]" if afc_on else "") + ("   brak odczytu: słuchaj" if band == 2 else ""), 16, pm if afc_on else pd)
	draw_rect(m, pd, false, 2.0)
	if band != 2:
		draw_rect(Rect2(m.position + Vector2(3, 3), Vector2((m.size.x - 6.0) * best_strength, m.size.y - 6.0)),
			C_HOT if best_strength >= LOCK_THRESHOLD else pd)
	var lx := m.position.x + m.size.x * LOCK_THRESHOLD
	draw_line(Vector2(lx, m.position.y - 4.0), Vector2(lx, m.end.y + 4.0), pm, 1.0)

	# dekodowanie
	var p := Rect2(670, 490, 520, 26)
	var locked := best != null and best_strength >= LOCK_THRESHOLD
	var pcol := C_ODD if (best != null and best.anomaly) else pm
	_text(Vector2(670, 480), "DEKODOWANIE..." if locked else "DEKODER: brak sygnału", 16, pcol if locked else pd)
	draw_rect(p, pd, false, 2.0)
	if best != null and best.progress > 0.0:
		var frac := clampf(best.progress / best.need, 0.0, 1.0)
		draw_rect(Rect2(p.position + Vector2(3, 3), Vector2((p.size.x - 6.0) * frac, p.size.y - 6.0)), pcol)

	# seria, skaner, zdarzenie
	if combo > 0:
		_text(Vector2(90, 552), "SERIA x%.1f" % combo_mult(), 20, C_HOT)
		draw_rect(Rect2(230, 538, 120.0 * clampf(combo_t / COMBO_WINDOW, 0.0, 1.0), 12), C_HOT)
	if levels[U_SCAN] > 0:
		if band == 2:
			_text(Vector2(380, 552), "SKANER [Spacja]: czyta widmo", 18, pd)
		elif scan_cd <= 0.0:
			_text(Vector2(380, 552), "SKANER [Spacja]", 18, pm)
		else:
			_text(Vector2(380, 552), "SKANER %.1f s" % scan_cd, 18, pd)
	if event_kind != Ev.NONE:
		var blink := 0.6 + 0.4 * sin(Time.get_ticks_msec() * 0.01)
		_text(Vector2(590, 552), "%s  (%d s)" % [_event_name(), int(ceil(event_t))], 20, Color(C_HOT, blink), HORIZONTAL_ALIGNMENT_RIGHT, 600)

	# dziennik
	var y := 592.0
	for i in log_lines.size():
		var a := 0.35 + 0.65 * float(i + 1) / log_lines.size()
		var col := pm
		if log_lines[i].contains("FRAGMENT") or log_lines[i].begins_with("..."):
			col = C_ODD
		elif log_lines[i].begins_with("!"):
			col = C_HOT
		_text(Vector2(90, y), log_lines[i], 18, Color(col, a))
		y += 26.0

	# miniatura stacji: to, co dzieje sie za twoimi plecami
	var mr := Rect2(MINI_POS, Station.SIZE * MINI_K)
	draw_rect(mr.grow(8.0), Color(0.0, 0.0, 0.0, 0.6))
	draw_rect(mr.grow(8.0), pd, false, 1.0)
	st.draw(self, MINI_POS, MINI_K, true, font, pm, pd)
	_text(Vector2(mr.position.x - 8.0, mr.position.y - 14.0), "STACJA [Esc]", 13, pd)

	if not st.power:
		draw_rect(BAND, Color(0.0, 0.0, 0.0, 0.9))
		_text(Vector2(BAND.position.x, BAND.get_center().y), "BRAK ZASILANIA", 40, C_HOT, HORIZONTAL_ALIGNMENT_CENTER, BAND.size.x)
		_text(Vector2(BAND.position.x, BAND.get_center().y + 36.0), "Esc: odejdź od konsoli i sprawdź generator", 18, pd, HORIZONTAL_ALIGNMENT_CENTER, BAND.size.x)
	elif not st.antenna_ok:
		_text(Vector2(BAND.position.x + 12.0, BAND.end.y - 12.0), "ANTENA USZKODZONA - okno strojenia o połowę węższe", 16, C_HOT)


func _draw_night() -> void:
	_text(Vector2(90, 70), "NOC %d" % shift_no, 28, pm)
	_text(Vector2(0, 70), _clock(), 40, C_HOT if st.night_len - st.night_t < 15.0 else pm, HORIZONTAL_ALIGNMENT_CENTER, SCREEN.x)
	_text(Vector2(790, 70), "DANE: %d" % shift_data, 28, pm, HORIZONTAL_ALIGNMENT_RIGHT, 400)

	st.draw(self, ST_POS, 1.0, false, font, pm, pd)

	# lewy panel: gdzie jestes i co mozesz zrobic
	_text(Vector2(40, 190), "JESTEŚ:", 15, pd)
	_text(Vector2(40, 218), "w drodze..." if st.is_moving() else Station.NAMES[st.op_room], 22, pm)
	if st.act_id != "":
		var bar := Rect2(40, 262, 280, 22)
		draw_rect(bar, pd, false, 2.0)
		draw_rect(Rect2(bar.position + Vector2(3, 3), Vector2((bar.size.x - 6.0) * (1.0 - st.act_left / st.act_total), bar.size.y - 6.0)), C_HOT)

	# prawy panel: stan stacji
	var x := 970.0
	_text(Vector2(x, 190), "GENERATOR", 15, pd)
	_text(Vector2(x, 216), "pracuje" if st.power else "ZGASŁ", 22, pm if st.power else C_HOT)
	_text(Vector2(x, 262), "ANTENA", 15, pd)
	_text(Vector2(x, 288), "sprawna" if st.antenna_ok else "USZKODZONA", 22, pm if st.antenna_ok else C_HOT)
	_text(Vector2(x, 334), "CZAS NASŁUCHU", 15, pd)
	var tl := maxi(int(ceil(time_left)), 0)
	@warning_ignore("integer_division")
	_text(Vector2(x, 360), ("%d:%02d" % [tl / 60, tl % 60]) if tl > 0 else "wyczerpany", 22, pm if tl > 0 else pd)
	_text(Vector2(x, 406), "AUTOMATY", 15, pd)
	var working := auto_targets.size() if (st.power and time_left > 0.0) else 0
	if working > 0:
		_text(Vector2(x, 432), "%d pracuje" % working, 22, pm)
	elif levels[U_AUTO] == 0:
		_text(Vector2(x, 432), "brak", 22, pd)
	elif band == 2:
		_text(Vector2(x, 432), "ślepe", 22, C_HOT)
		_text(Vector2(x, 454), "nie widzą martwego pasma", 13, pd)
	elif st.power and time_left > 0.0:
		# automaty biora tylko zwykle sygnaly; gdy pasmo zapcha sie trudnymi, czekaja
		_text(Vector2(x, 432), "czekają", 22, C_HOT)
		_text(Vector2(x, 454), "pasmo zapchane trudnymi sygnałami", 13, pd)
	else:
		_text(Vector2(x, 432), "stoją", 22, pd)

	if enc_on:
		_draw_encounter()
		return
	if msg_t > 0.0:
		_text(Vector2(0, 664), msg_text, 19, Color(C_ODD, minf(msg_t / 1.5, 1.0)), HORIZONTAL_ALIGNMENT_CENTER, SCREEN.x)
	_text(Vector2(0, 702), "Kliknij pomieszczenie, żeby tam przejść. Noc kończy się o 06:00 albo gdy pójdziesz spać.", 14, pd, HORIZONTAL_ALIGNMENT_CENTER, SCREEN.x)


func _draw_station() -> void:
	if just_finished:
		_text(Vector2(0, 80), "KONIEC NOCY %d" % shift_no, 44, pm, HORIZONTAL_ALIGNMENT_CENTER, SCREEN.x)
		_text(Vector2(0, 122), "Sygnały: %d     Dane: +%d     Najdłuższa seria: %d" % [shift_count, shift_data, best_combo], 20, pm, HORIZONTAL_ALIGNMENT_CENTER, SCREEN.x)
	else:
		_text(Vector2(0, 90), "DZIEŃ - ZAOPATRZENIE", 44, pm, HORIZONTAL_ALIGNMENT_CENTER, SCREEN.x)
	_text(Vector2(0, 172), "DO WYDANIA: %d" % total_data, 32, C_HOT, HORIZONTAL_ALIGNMENT_CENTER, SCREEN.x)
	if day_note != "":
		_text(Vector2(90, 600), day_note, 17, C_ODD)
	if just_finished and not night_msgs.is_empty():
		_text(Vector2(0, 274), "Przechwycone wiadomości tej nocy: %d. Przeczytasz je w Dzienniku." % night_msgs.size(), 15, C_HOT, HORIZONTAL_ALIGNMENT_CENTER, SCREEN.x)

	var total := FRAGMENTS.size() if levels[U_TX] > 0 else DEEP_FRAGS
	if new_fragment != "":
		_text(Vector2(0, 212), "ODEBRANO FRAGMENT %d/%d" % [fragments_got.size(), total], 16, C_ODD, HORIZONTAL_ALIGNMENT_CENTER, SCREEN.x)
		_text(Vector2(0, 244), "\"%s\"" % new_fragment, 20, C_ODD, HORIZONTAL_ALIGNMENT_CENTER, SCREEN.x)
	elif not fragments_got.is_empty():
		var hint := "Fragmenty transmisji: %d/%d" % [fragments_got.size(), total]
		if fragments_got.size() >= FRAGMENTS.size():
			hint += "   -   następnej nocy przyjdzie zmiennik" if band == 2 else "   -   komplet: przełącz pasmo na MARTWE"
		elif fragments_got.size() >= DEEP_FRAGS and levels[U_TX] == 0:
			hint += "   -   zostało im odpowiedzieć: zbuduj Nadajnik"
		elif fragments_got.size() >= DEEP_FRAGS and band != 2:
			hint += "   -   reszta nadaje na martwym paśmie"
		elif fragments_got.size() >= SHALLOW_FRAGS and fragments_got.size() < DEEP_FRAGS and band == 0:
			hint += "   -   reszta nadaje niżej, w paśmie głębokim"
		_text(Vector2(0, 212), hint, 16, pd, HORIZONTAL_ALIGNMENT_CENTER, SCREEN.x)
		_text(Vector2(0, 244), "\"%s\"" % fragments_got[-1], 20, Color(C_ODD, 0.6), HORIZONTAL_ALIGNMENT_CENTER, SCREEN.x)
	elif shift_no >= ANOMALY_FROM_SHIFT:
		_text(Vector2(0, 232), "Na paśmie pojawia się coś, czego nie ma w spisie stacji.", 18, pd, HORIZONTAL_ALIGNMENT_CENTER, SCREEN.x)


func _open_log() -> void:
	log_from = state
	log_scroll = 0.0
	_set_state(State.LOG)


func _close_log() -> void:
	_set_state(log_from)


func _set_log_tab(i: int) -> void:
	log_tab = i
	log_scroll = 0.0
	_set_state(State.LOG)


func _log_entries() -> Array:
	# [tekst, kolor, rozmiar, odstep po]
	var out: Array = []
	var dimc := pd.lerp(pm, 0.45)
	match log_tab:
		0:
			var cap := FRAGMENTS.size() if levels[U_TX] > 0 else (DEEP_FRAGS if levels[U_DEEP] > 0 else SHALLOW_FRAGS)
			out.append(["Fragmenty transmisji: %d z %d" % [mini(fragments_got.size(), cap), cap], pm, 20, 14.0])
			for i in cap:
				if i < fragments_got.size():
					out.append(["%2d.  %s" % [i + 1, fragments_got[i]], C_ODD, 17, 8.0])
				else:
					out.append(["%2d.  · · ·" % (i + 1), dimc, 17, 8.0])
		1:
			var silent := 0
			for sd in SENDERS:
				var n := int(st.flags.get("inbox_" + String(sd["id"]), 0))
				var msgs: Array = sd["msgs"]
				if n == 0:
					silent += 1
					continue
				out.append(["%s   (%d z %d)" % [sd["name"], n, msgs.size()], pm, 20, 8.0])
				for i in n:
					out.append(["\"%s\"" % msgs[i][1], C_HOT.lerp(pm, 0.35), 17, 6.0])
				if n < msgs.size():
					out.append(["· · ·", dimc, 17, 6.0])
				out[-1][3] = 22.0
			if silent > 0:
				out.append(["Nadawcy, od których nic jeszcze nie przechwyciłeś: %d. Słuchaj rzadkich sygnałów." % silent, dimc, 17, 8.0])
			if out.is_empty():
				out.append(["Na razie nic. Wiadomości przychodzą na rzadkich sygnałach.", dimc, 17, 8.0])
		2:
			var notes := 0
			for key in STATION_NOTES:
				if st.flags.has(key):
					notes += 1
			out.append(["Notatki ze stacji", pm, 20, 8.0])
			for key in STATION_NOTES:
				out.append([String(STATION_NOTES[key]) if st.flags.has(key) else "· · ·", dimc if not st.flags.has(key) else pm.lerp(C_ODD, 0.3), 17, 6.0])
			out[-1][3] = 22.0
			if st.flags.has("k7_open"):
				var tn := int(st.flags.get("tape_n", 0))
				out.append(["Taśmy z K-7   (%d z %d)" % [tn, TAPES.size()], pm, 20, 8.0])
				for i in TAPES.size():
					out.append([TAPES[i] if i < tn else "· · ·", C_ODD if i < tn else dimc, 17, 6.0])
				out[-1][3] = 22.0
			var wn := mini(int(st.flags.get("whispers", 0)), WHISPERS.size())
			out.append(["Szepty   (%d z %d)" % [wn, WHISPERS.size()], pm, 20, 8.0])
			for i in WHISPERS.size():
				out.append(["\"%s\"" % WHISPERS[i] if i < wn else "· · ·", C_ODD if i < wn else dimc, 17, 6.0])
	return out


func _draw_log() -> void:
	_text(Vector2(90, 70), "DZIENNIK OPERATORA", 40, pm)
	var area := Rect2(90, 156, 1100, 530)
	draw_rect(area.grow(10.0), pd, false, 1.0)
	var y := area.position.y - log_scroll
	var total := 0.0
	for e in _log_entries():
		var size_px := int(int(e[2]) * font_k)
		var h := font.get_multiline_string_size(String(e[0]), HORIZONTAL_ALIGNMENT_LEFT, area.size.x, size_px).y
		if y >= area.position.y - 1.0 and y + h <= area.end.y + 1.0:
			draw_multiline_string(font, Vector2(area.position.x, y + size_px * 0.8), String(e[0]), HORIZONTAL_ALIGNMENT_LEFT, area.size.x, size_px, -1, e[1])
		y += h + float(e[3])
		total += h + float(e[3])
	log_total_h = total
	if total > area.size.y:
		var frac := clampf(log_scroll / (total - area.size.y), 0.0, 1.0)
		var bar_h := area.size.y * area.size.y / total
		draw_rect(Rect2(area.end.x + 4.0, area.position.y + (area.size.y - bar_h) * frac, 4.0, bar_h), pd)
		_text(Vector2(0, 708), "kółko myszy: przewijanie", 13, pd, HORIZONTAL_ALIGNMENT_CENTER, SCREEN.x)


func _ending_total() -> float:
	var n := 0
	for l in _ending_lines():
		n += l.length()
	return n / 32.0 + _ending_lines().size() * 1.6 + 2.5


func _draw_ending() -> void:
	# tekst pojawia sie litera po literze, linijka po linijce
	var lines := _ending_lines()
	var t := end_t
	var y := 230.0
	for l in lines:
		var shown := int(clampf(t * 32.0, 0.0, l.length()))
		if shown <= 0:
			break
		_text(Vector2(0, y), l.substr(0, shown), 24, C_MAIN_DEAD, HORIZONTAL_ALIGNMENT_CENTER, SCREEN.x)
		t -= l.length() / 32.0 + 1.6
		y += 48.0
	if t > 0.0:
		var a := clampf(t / 2.0, 0.0, 1.0)
		_text(Vector2(0, y + 50.0), "KONIEC", 56, Color(C_MAIN_DEAD, a), HORIZONTAL_ALIGNMENT_CENTER, SCREEN.x)
		_text(Vector2(0, y + 92.0), "Nasłuch skończony." if ending_kind == "B" else "Nasłuch trwa.", 20, Color(C_DIM_DEAD.lerp(C_MAIN_DEAD, 0.5), a), HORIZONTAL_ALIGNMENT_CENTER, SCREEN.x)


func _draw_encounter() -> void:
	var r := ENC_PANEL
	if enc_mode == 2:
		_draw_encounter_swap(r)
		return
	var silence := enc_mode == 1
	var warn := silence and enc_lunge_t <= 0.0 and enc_lunge_cd < ENC2_WARN
	var sig_col := C_HOT if (warn or (silence and enc_lunge_t > 0.0)) else C_ODD
	if silence:
		_text(Vector2(0, r.position.y - 8.0), "ONO CIĘ NAMIERZA.  UCIEKAJ WSKAŹNIKIEM:  A / D  albo mysz.  Żółte = zaraz skoczy", 16, C_ODD, HORIZONTAL_ALIGNMENT_CENTER, SCREEN.x)
	else:
		_text(Vector2(0, r.position.y - 8.0), "COŚ TU NADAJE.  DOSTRÓJ SIĘ:  A / D  albo przeciągnij myszą", 16, C_ODD, HORIZONTAL_ALIGNMENT_CENTER, SCREEN.x)
	draw_rect(r, Color(0.0, 0.0, 0.0, 0.8))
	draw_rect(r, C_ODD, false, 2.0)
	var n := 100
	var bw := r.size.x / n
	for i in n:
		var f := (i + 0.5) / n
		var d := (f - enc_freq) / (ENC_WIDTH * 1.2)
		var h := minf(noise_bars[i] * 0.22 + exp(-d * d) * 0.75, 0.96)
		var ph := h * (r.size.y - 4.0)
		draw_rect(Rect2(r.position.x + i * bw + 1.0, r.end.y - 2.0 - ph, bw - 2.0, ph), Color(sig_col if h > 0.3 else C_ODD, 0.35 + 0.65 * h))
	var dx := r.position.x + enc_dial * r.size.x
	draw_line(Vector2(dx, r.position.y - 6.0), Vector2(dx, r.end.y + 6.0), C_HOT, 2.0)
	# postep strojenia (fiolet) i uciekajacy czas (zolty)
	if silence:
		# tu pasek jest zly: pokazuje, jak bardzo cie namierzylo
		draw_rect(Rect2(r.position.x, r.end.y + 8.0, r.size.x * clampf(enc_prog / ENC2_CAUGHT, 0.0, 1.0), 6.0), C_HOT)
		draw_rect(Rect2(r.position.x, r.end.y + 18.0, r.size.x * clampf(enc_left / ENC_TIME, 0.0, 1.0), 4.0), C_ODD)
		return
	draw_rect(Rect2(r.position.x, r.end.y + 8.0, r.size.x * clampf(enc_prog / ENC_NEED, 0.0, 1.0), 6.0), C_ODD)
	draw_rect(Rect2(r.position.x, r.end.y + 18.0, r.size.x * clampf(enc_left / ENC_TIME, 0.0, 1.0), 4.0), C_HOT)


func _draw_encounter_swap(r: Rect2) -> void:
	_text(Vector2(0, r.position.y - 8.0), "DWA SYGNAŁY. JEDEN Z NICH TO TY: BIJE W RYTM SERCA. TRZYMAJ GO.", 16, C_ODD, HORIZONTAL_ALIGNMENT_CENTER, SCREEN.x)
	draw_rect(r, Color(0.0, 0.0, 0.0, 0.8))
	draw_rect(r, C_ODD, false, 2.0)
	var e1 := 0.35 + 0.65 * _hb_env(hb_clock)
	var e2 := 0.35 + 0.65 * enc_fake_env
	var n := 100
	var bw := r.size.x / n
	for i in n:
		var f := (i + 0.5) / n
		var d1 := (f - enc_freq) / (ENC_WIDTH * 1.2)
		var d2 := (f - enc_freq2) / (ENC_WIDTH * 1.2)
		var h := minf(noise_bars[i] * 0.2 + exp(-d1 * d1) * 0.75 * e1 + exp(-d2 * d2) * 0.75 * e2, 0.96)
		var ph := h * (r.size.y - 4.0)
		draw_rect(Rect2(r.position.x + i * bw + 1.0, r.end.y - 2.0 - ph, bw - 2.0, ph), Color(C_ODD, 0.35 + 0.65 * h))
	var dx := r.position.x + enc_dial * r.size.x
	draw_line(Vector2(dx, r.position.y - 6.0), Vector2(dx, r.end.y + 6.0), C_HOT, 2.0)
	# fiolet: postep na prawdziwym; zolty: jak blisko jestes pomylki
	draw_rect(Rect2(r.position.x, r.end.y + 8.0, r.size.x * clampf(enc_prog / ENC3_NEED, 0.0, 1.0), 6.0), C_ODD)
	draw_rect(Rect2(r.position.x, r.end.y + 18.0, r.size.x * clampf(enc_fake_prog / ENC3_FAKE, 0.0, 1.0), 4.0), C_HOT)
