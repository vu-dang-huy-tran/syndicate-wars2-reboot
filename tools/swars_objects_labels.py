"""swars_objects_labels.py – Handbeschriftung der 1444 Original-SW-Objekte (für tools/swars_objects_catalog.py).

Jedes Objekt wurde auf Kontaktbögen (je 36 Vorschaubilder, sortiert nach Typ und Formfamilie) angesehen und hier
beschrieben: was man sieht, nicht was es im Spiel "ist".

KINDS:  Art -> (Name EN, Name DE, Kategorie, Beschreibung EN, Beschreibung DE, Stichwörter EN+DE mit Synonymen)
LABELS: eine Zeile je Gruppe gleich aussehender Objekte:
        "nnnn nnnn ... | art | Name EN | Name DE | Beschreibung EN | Beschreibung DE | weitere Stichwörter"
        leere Felder = Vorgabe der Art; nnnn = Nummer aus swo_nnnn
"""

KINDS = {
    # --- Gebäude
    "office_tower": ("Office tower", "Bürohochhaus", "tower",
                     "Tall office tower with rows of windows", "Hohes Bürohaus mit Fensterreihen",
                     "tower skyscraper high-rise office windows turm hochhaus wolkenkratzer buero fenster"),
    "office_block": ("Office block", "Bürogebäude", "building",
                     "Flat-roofed office building with window bands", "Bürogebäude mit Flachdach und Fensterbändern",
                     "office block building windows flat roof buero gebaeude haus fenster flachdach"),
    "tech_building": ("Tech building", "Technikgebäude", "building",
                      "Grey block with technical panelling and roof vents",
                      "Grauer Block mit technischer Verkleidung und Lüftungsgittern auf dem Dach",
                      "building tech technical grey block gebaeude technik grau block lueftung"),
    "industrial": ("Industrial building", "Industriegebäude", "building",
                   "Industrial building", "Industriegebäude",
                   "industrial factory plant building industrie fabrik werk anlage gebaeude"),
    "warehouse": ("Warehouse", "Lagerhalle", "building",
                  "Hall with a flat roof and large doors", "Halle mit Flachdach und großen Toren",
                  "warehouse hall hangar depot storage lagerhalle halle lager hangar depot"),
    "house": ("House", "Haus", "building", "Small building", "Kleines Gebäude",
              "house home building haus wohnhaus gebaeude"),
    "residential": ("Apartment block", "Wohnblock", "building", "Residential block with many windows",
                    "Wohnblock mit vielen Fenstern",
                    "apartment residential housing flats block wohnblock wohnhaus wohnungen plattenbau"),
    "asian_house": ("Pagoda-style house", "Haus im Pagodenstil", "building",
                    "House with stacked, tiered roofs in East-Asian style",
                    "Haus mit gestaffelten Dächern im ostasiatischen Stil",
                    "pagoda asian japanese chinese tiered roof pagode asiatisch japanisch chinesisch dach"),
    "temple": ("Temple hall", "Tempelhalle", "building",
               "Long hall with a tiled roof and upswept ridge ends like a temple",
               "Lange Halle mit Ziegeldach und hochgezogenen Firstenden wie ein Tempel",
               "temple shrine hall pagoda japanese roof tempel schrein halle japanisch dach"),
    "rotunda": ("Rotunda", "Rundbau", "building", "Round building", "Runder Bau",
                "round circular rotunda cylinder rund rundbau zylinder kreis"),
    "tank": ("Storage tank", "Tank", "industrial", "Cylindrical storage tank", "Runder Speichertank",
             "tank silo storage container cylinder tank silo speicher behaelter zylinder"),
    "hospital": ("Clinic", "Klinik", "building", "Building marked with a green cross", "Gebäude mit grünem Kreuz",
                 "hospital clinic medical cross krankenhaus klinik arzt kreuz"),
    "shop": ("Shop", "Laden", "building", "Small shop building", "Kleines Ladengebäude",
             "shop store kiosk market laden geschaeft kiosk markt"),
    "bunker": ("Bunker", "Bunker", "building", "Low armoured bunker", "Niedriger gepanzerter Bunker",
               "bunker fortified armoured military bunker befestigt gepanzert militaer"),
    "ruin": ("Ruin", "Ruine", "ruin", "Damaged, partly collapsed building", "Beschädigtes, teils eingestürztes Gebäude",
             "ruin ruined damaged destroyed rubble ruine kaputt zerstoert truemmer eingestuerzt"),
    "building": ("Building", "Gebäude", "building", "", "", "building gebaeude haus"),
    "tower": ("Tower", "Turm", "tower", "Tall tower", "Hoher Turm", "tower turm hoch"),
    "pylon": ("Pylon", "Pylon", "structure", "Tall pylon or mast", "Hoher Pylon oder Mast",
              "pylon mast pole column pylon mast pfahl saeule"),
    "antenna": ("Antenna mast", "Antennenmast", "structure", "Mast with antennas", "Mast mit Antennen",
                "antenna aerial mast radio transmitter antenne mast funk sender"),
    "chimney": ("Chimney", "Schornstein", "industrial", "Industrial chimney stack", "Industrieschornstein",
                "chimney smokestack stack schornstein schlot kamin"),
    "pipe": ("Pipeline", "Rohrleitung", "industrial", "Large pipes", "Große Rohre",
             "pipe pipeline tube duct rohr rohrleitung leitung"),
    "platform": ("Platform", "Plattform", "structure", "Raised platform", "Erhöhte Plattform",
                 "platform deck plattform podest"),
    "landing_pad": ("Landing pad", "Landeplatz", "structure", "Landing platform for aircraft",
                    "Landeplattform für Fluggeräte",
                    "landing pad helipad heliport platform landeplatz hubschrauberlandeplatz plattform"),
    "stairs": ("Stairs", "Treppe", "structure", "Flight of steps", "Treppenaufgang",
               "stairs steps staircase treppe stufen aufgang"),
    "ramp": ("Ramp", "Rampe", "structure", "Sloped ramp", "Schräge Rampe", "ramp slope rampe schraege auffahrt"),
    "bridge": ("Bridge", "Brücke", "bridge", "Bridge section", "Brückenteil",
               "bridge viaduct span bruecke viadukt ueberfuehrung"),
    "road_bridge": ("Road bridge section", "Straßenbrückenteil", "bridge",
                    "Road deck on arches with a yellow centre line and lights along the edges",
                    "Fahrbahn auf Bögen mit gelber Mittellinie und Lichtern an den Rändern",
                    "bridge road viaduct arches street bruecke strasse viadukt boegen fahrbahn"),
    "walkway": ("Walkway", "Fußgängersteg", "bridge", "Elevated walkway", "Erhöhter Fußgängersteg",
                "walkway footbridge skywalk catwalk steg fussgaengerbruecke laufsteg"),
    "wall": ("Wall", "Mauer", "wall", "Wall segment", "Mauerstück", "wall barrier mauer wand sperre"),
    "fence": ("Mesh fence", "Maschendrahtzaun", "fence", "Wire-mesh fence on steel posts",
              "Maschendrahtzaun an Stahlpfosten",
              "fence mesh wire chain-link barrier zaun maschendraht gitter drahtzaun absperrung"),
    "fence_corner": ("Mesh fence corner", "Zaunecke", "fence", "Corner piece of a wire-mesh fence",
                     "Eckstück eines Maschendrahtzauns",
                     "fence corner mesh wire zaun ecke maschendraht gitter"),
    "fence_broken": ("Broken fence", "Kaputter Zaun", "fence", "Fallen or bent wire-mesh fence panel",
                     "Umgestürztes oder verbogenes Zaunfeld",
                     "fence broken fallen damaged mesh zaun kaputt umgefallen beschaedigt maschendraht"),
    "gate": ("Gate", "Tor", "gate", "Gateway", "Tordurchfahrt",
             "gate gateway entrance barrier checkpoint tor einfahrt durchfahrt schranke kontrollpunkt"),
    "sign_board": ("Signboard on stand", "Tafel auf Gestell", "sign",
                   "Slanted board on steel lattice legs", "Schräge Tafel auf Stahlgitterbeinen",
                   "sign board signboard billboard panel stand tafel schild anzeigetafel gestell"),
    "neon_sign": ("Neon sign", "Leuchtreklame", "sign", "Illuminated sign", "Leuchtendes Schild",
                  "neon sign advert lettering glowing leuchtreklame neon schild werbung leuchtschrift"),
    "billboard": ("Video billboard", "Videowand", "billboard", "Large screen between steel frames",
                  "Großer Bildschirm zwischen Stahlgestellen",
                  "billboard screen video advert display videowand bildschirm werbung anzeige leinwand"),
    "statue": ("Statue", "Statue", "statue", "Statue", "Statue",
               "statue sculpture monument figure art statue skulptur denkmal figur kunst"),
    "spire": ("Twisted spire", "Gedrehte Spitze", "sculpture",
              "Thin, twisted dark spire, like a dead tree or a rock needle",
              "Dünne, gedrehte dunkle Spitze, wie ein toter Baum oder eine Felsnadel",
              "spire spike twisted sculpture dead tree trunk rock needle spitze nadel gedreht skulptur toter baum "
              "stamm felsnadel"),
    "tree": ("Tree", "Baum", "plant", "Tree", "Baum", "tree plant baum pflanze"),
    "planter": ("Planter", "Pflanzbeet", "plant", "Bed of greenery", "Beet mit Grün",
                "planter plants greenery garden beet pflanzen gruen garten"),
    "crate": ("Open crate", "Offene Kiste", "prop",
              "Small cube-shaped box with corrugated flaps folded open",
              "Kleine würfelförmige Kiste mit aufgeklappten Wellblechklappen",
              "crate box container flaps cargo kiste box kiste klappen fracht wuerfel"),
    "container": ("Container", "Container", "prop", "Cargo container", "Frachtcontainer",
                  "container cargo shipping box container fracht kiste"),
    "debris": ("Wreckage", "Wrackteil", "debris", "Twisted wreckage", "Verbogenes Wrackteil",
               "wreck wreckage debris scrap junk wrack truemmer schrott teil"),
    "girders": ("Steel girders", "Stahlträger", "debris", "Pile of steel lattice girders",
                "Haufen aus Stahlgitterträgern",
                "girders truss lattice steel scaffold beams traeger stahl gitter geruest balken"),
    "machine": ("Machine", "Maschine", "industrial", "Machinery", "Maschinenanlage",
                "machine machinery generator engine maschine anlage generator"),
    "vent": ("Vent unit", "Lüftungsanlage", "prop", "Ventilation unit", "Lüftungsanlage",
             "vent ventilation fan air conditioning lueftung ventilator klimaanlage"),
    "dome": ("Dome", "Kuppel", "dome", "Dome", "Kuppel", "dome cupola hemisphere kuppel halbkugel"),
    "rotor": ("Rotor", "Rotor", "rotor", "Large rotor with blades", "Großer Rotor mit Blättern",
              "rotor fan propeller blades wind turbine windmill rotor propeller fluegel windrad"),
    "gun": ("Gun turret", "Geschützturm", "weapon mount", "Mounted twin-barrel gun", "Fest montiertes Zwillingsgeschütz",
            "gun turret cannon weapon mounted twin geschuetz kanone waffe turm stellung"),
    "station": ("Train station", "Bahnhof", "train station", "Station with platform and stairs",
                "Bahnhof mit Bahnsteig und Treppen",
                "train station platform stairs bahnhof bahnsteig haltestelle treppe"),
    "track": ("Monorail track section", "Schwebebahn-Gleisstück", "train track",
              "Section of monorail track: dark riveted deck with sloping side panels",
              "Gleisstück der Schwebebahn: dunkles genietetes Deck mit schrägen Seitenplatten",
              "train track rail monorail railway pillar gleis schiene einschienenbahn schwebebahn bahn pfeiler"),
    "tube": ("Shuttle tube", "Transportröhre", "shuttle tube", "Glass transport tube piece",
             "Stück einer gläsernen Transportröhre",
             "shuttle tube pipe glass transport tunnel roehre transportroehre glas rohr"),
    "road": ("Elevated road piece", "Hochstraßenstück", "road piece", "Piece of elevated roadway",
             "Stück einer Hochstraße",
             "road street highway elevated ramp strasse hochstrasse fahrbahn auffahrt"),
    "vehicle": ("Parked hover car", "Geparkter Schwebewagen", "vehicle", "Parked hover car", "Geparkter Schwebewagen",
                "car vehicle hover hovercar parked auto fahrzeug wagen schwebewagen geparkt"),
    "wreck": ("Car wreck", "Autowrack", "vehicle", "Burnt-out wreck of a hover car", "Ausgebranntes Wrack eines Schwebewagens",
              "wreck car vehicle burnt destroyed wrack auto fahrzeug ausgebrannt zerstoert schrott"),
    "shelter": ("Shelter frame", "Unterstand", "structure", "Open frame of roof slab, one wall and floor slab",
                "Offener Rahmen aus Dachplatte, einer Wand und Bodenplatte",
                "shelter carport canopy frame unterstand carport ueberdachung rahmen"),
    "police": ("Police station", "Polizeiwache", "building", "Blue building with POLICE lettering",
               "Blaues Gebäude mit POLICE-Schriftzug",
               "police station cops law polizei wache polizeiwache revier"),
    "boat": ("Cargo boat", "Frachtschiff", "vehicle", "Boat", "Schiff",
             "boat ship vessel cargo barge freighter boot schiff frachter kahn frachtschiff lastkahn"),
    "stadium": ("Stadium", "Stadion", "building", "Stadium with tiered stands", "Stadion mit Rängen",
                "stadium arena stands sports stadion arena tribuene sport"),
    "lamp_post": ("Street lamp", "Straßenlaterne", "street furniture", "Thin lamp post with a lamp head",
                  "Dünner Laternenmast mit Lampenkopf",
                  "lamp street light lamppost pole laterne strassenlaterne lampe licht mast"),
    "rocket": ("Rocket", "Rakete", "monument", "Upright rocket", "Aufrecht stehende Rakete",
               "rocket missile spaceship launch rakete flugkoerper raumschiff start"),
    "obelisk": ("Obelisk", "Obelisk", "monument", "Tall pointed obelisk", "Hoher spitzer Obelisk",
                "obelisk monument needle pillar obelisk denkmal nadel saeule"),
    "prop": ("Object", "Objekt", "prop", "", "", "object prop objekt"),
}

LABEL_TEXT = r"""
0001 0881 | office_tower | Office tower with red window bands | Bürohochhaus mit roten Fensterbändern | Square office tower, red and white window bands on every floor, blue-grey corner piers | Quadratisches Bürohochhaus, rot-weiße Fensterbänder auf jeder Etage, blaugraue Eckpfeiler | red rot
0002 | office_block | Low office block with lit window bands | Flaches Bürogebäude mit Leuchtfensterbändern | Wide, low block with many rows of pale lit windows and a flat roof | Breiter, flacher Block mit vielen Reihen heller Fenster und Flachdach |
0003 0004 0093 0022 | road_bridge | | | | |
0005 | tech_building | Grey building with neon sign | Graues Gebäude mit Leuchtreklame | Grey block with a vertical green neon sign on the side | Grauer Block mit senkrechter grüner Leuchtreklame an der Seite | neon sign schild leuchtreklame
0006 0029 0030 | tech_building | | | | |
0008 0725 0786 | office_block | Office block with yellow window bands | Bürogebäude mit gelben Fensterbändern | Block with continuous yellow window bands on every floor and a grey flat roof | Block mit durchgehenden gelben Fensterbändern auf jeder Etage und grauem Flachdach | yellow gelb
0009 0316 0323 0747 0748 0768 0962 1055 | sign_board | Signboard with faded graphic | Tafel mit verblasstem Bild | Slanted board on steel lattice legs, faded grey graphic | Schräge Tafel auf Stahlgitterbeinen, verblasstes graues Bild |
0211 0212 0413 0428 0919 0932 0956 | sign_board | Blank signboard on stand | Leere Tafel auf Gestell | | |
0010 | industrial | Red corrugated industrial block | Rotes Wellblech-Industriegebäude | Red corrugated walls on a white base, hazard stripes around the roof | Rote Wellblechwände auf weißem Sockel, Warnstreifen um das Dach | red rot corrugated wellblech hazard warnstreifen
0011 0013 0019 0026 0119 0121 0236 0379 0658 0967 1047 1120 | spire | | | | |
0012 0016 | asian_house | | | | |
0662 | temple | | | | |
0015 | neon_sign | BULLFROG sign between pillars | BULLFROG-Schild zwischen Pfeilern | Large white BULLFROG lettering in a frame between two stone pillars | Große weiße BULLFROG-Schrift in einem Rahmen zwischen zwei Steinpfeilern | bullfrog logo lettering schriftzug
0025 | neon_sign | BULLFROG billboard | BULLFROG-Werbetafel | White BULLFROG lettering on a black board held by steel frames | Weiße BULLFROG-Schrift auf schwarzer Tafel zwischen Stahlgestellen | bullfrog logo billboard werbetafel
0032 | neon_sign | Ramen neon billboard | Ramen-Leuchtreklame | Board with Japanese neon text (ramen advert) between steel frames | Tafel mit japanischer Leuchtschrift (Ramen-Werbung) zwischen Stahlgestellen | ramen japanese japanisch nudeln noodles food essen
0017 | statue | Statue: figure holding a red ball, with rays | Statue: Figur hält rote Kugel, mit Strahlen | Thin stick figure holding a red ball above its head, spiky rays fan out behind it | Dünne Strichfigur hält eine rote Kugel über dem Kopf, dahinter fächern spitze Strahlen auf | man person figure holds holding raises ball sphere globe orb red mann mensch figur haelt halten kugel ball globus rot strahlen sonne
0020 0447 | statue | Statue: man holding a red ball | Statue: Mann hält rote Kugel | Thin figure standing upright and holding a red ball over its head with both arms | Dünne Figur steht aufrecht und hält eine rote Kugel mit beiden Armen über den Kopf | man person figure holds holding raises lifts ball sphere globe orb red mann mensch figur haelt halten hebt kugel ball globus rot atlas
0018 | rotunda | Round rotunda with lit windows | Rundbau mit Leuchtfenstern | Round, tapering building ringed with rows of lit windows on a red base ring, like a flying saucer | Runder, nach oben schmaler werdender Bau mit Reihen heller Fenster auf rotem Sockelring, wie eine fliegende Untertasse | ufo saucer untertasse windows fenster red rot
0021 | tech_building | Block with white light strips on brick base | Block mit weißen Lichtleisten auf Ziegelsockel | Grey block with tall white light strips, red brick ground floor | Grauer Block mit hohen weißen Lichtleisten, Erdgeschoss aus rotem Ziegel | brick ziegel light strips lichtleisten
0023 0921 1012 | warehouse | Warehouse with skylights | Lagerhalle mit Oberlichtern | Broad hall with rows of skylights on the roof and buttresses at the corners | Breite Halle mit Reihen von Oberlichtern auf dem Dach und Stützpfeilern an den Ecken | skylights oberlichter
0024 0136 | tank | Radioactive storage tank | Radioaktiver Speichertank | Octagonal white tank with a yellow radiation warning sign | Achteckiger weißer Tank mit gelbem Strahlenwarnzeichen | radioactive nuclear radiation hazard radioaktiv atom strahlung warnung white weiss
0027 0672 | office_tower | Tower with lit window columns on four feet | Turm mit Leuchtfenstersäulen auf vier Füßen | Tall octagonal tower with columns of lit windows, standing on four splayed feet | Hoher achteckiger Turm mit Säulen heller Fenster, auf vier gespreizten Füßen | octagonal achteckig feet fuesse
0028 0091 0324 0385 0414 0927 0971 0976 0979 1006 1007 1008 1009 1121 | crate | | | | |
0031 0045 0046 | girders | | | | |
0433 | girders | Collapsed steel lattice | Eingestürztes Stahlgerüst | Flattened heap of steel lattice girders | Flachgedrückter Haufen aus Stahlgitterträgern | collapsed eingestuerzt
0542 0711 0712 0893 | track | Monorail track piece with mast | Schwebebahn-Gleisstück mit Mast | Short dark track deck with a sloping support panel and a thin mast | Kurzes dunkles Gleisdeck mit schräger Stützplatte und dünnem Mast | mast antenna antenne
0041 0048 0054 0097 0157 0280 0293 0310 0583 0591 0628 0765 0769 0770 0920 0966 1099 1289 | fence | | | | |
1102 | fence | Flat fence strip | Flacher Zaunstreifen | A fence lying flat on the ground (almost invisible) | Flach am Boden liegender Zaun (kaum sichtbar) |
0042 0101 0102 0155 0156 0374 0614 0615 0187 0189 0383 0622 0741 0849 0854 0868 | fence | Mesh fence panel | Zaunfeld | Single panel of wire-mesh fence | Einzelnes Feld eines Maschendrahtzauns |
0861 0862 | fence | Low mesh fence with rail | Niedriger Zaun mit Handlauf | Low wire-mesh fence with a top rail | Niedriger Maschendrahtzaun mit Handlauf | railing gelaender handlauf
0738 0043 0161 0165 0184 0185 0186 0191 0192 0346 0371 0372 0373 0405 0613 0616 0636 0812 0960 | fence_corner | | | | |
0739 1081 1285 1296 | fence_broken | Fallen fence panel | Umgefallenes Zaunfeld | | |
0907 0915 | fence_broken | Bent fence corner | Verbogene Zaunecke | | |
1315 1316 | fence_broken | Fence panel lying flat | Flach liegendes Zaunfeld | | |
0044 0429 0430 0431 | girders | | | | |
0442 | girders | Collapsed steel lattice | Eingestürztes Stahlgerüst | Flattened heap of steel lattice girders | Flachgedrückter Haufen aus Stahlgitterträgern | collapsed eingestuerzt
0047 0051 0206 0793 0994 1412 1413 1416 | crate | | | | |
0049 | walkway | Long low railing | Langes niedriges Geländer | Two thin parallel rails running along the ground for 30 m | Zwei dünne parallele Geländerstangen, 30 m lang, knapp über dem Boden | railing rail handrail gelaender handlauf
0050 0917 | neon_sign | MANGA sign between pillars | MANGA-Schild zwischen Pfeilern | White board with a red-black MANGA logo and kanji between two stone pillars | Weiße Tafel mit rot-schwarzem MANGA-Logo und Kanji zwischen zwei Steinpfeilern | manga logo kanji japanese japanisch
0052 | neon_sign | MANGA billboard | MANGA-Werbetafel | White board with a red-black MANGA logo held by steel frames | Weiße Tafel mit rot-schwarzem MANGA-Logo zwischen Stahlgestellen | manga logo kanji billboard werbetafel
0059 0808 0809 0068 0070 0810 0072 | walkway | Walkway section with railings | Stegstück mit Geländer | Short straight walkway with railings on both sides | Kurzes gerades Stegstück mit Geländer auf beiden Seiten | railing gelaender
0069 | walkway | Walkway with steps | Steg mit Treppe | Narrow walkway with a railing and a short flight of steps at one end | Schmaler Steg mit Geländer und kurzer Treppe an einem Ende | stairs steps treppe stufen railing gelaender
0060 0618 | office_tower | Tower with pyramid roof | Turm mit Pyramidendach | Square tower with cream window bands and a pointed pyramid roof on a ribbed base | Quadratischer Turm mit cremefarbenen Fensterbändern und spitzem Pyramidendach auf geripptem Sockel | pyramid pyramide roof dach cream creme
0063 0265 0820 1355 | pylon | Steel lattice column | Stahlgitterstütze | Upright square steel lattice column | Aufrechte quadratische Stahlgitterstütze | lattice truss steel gitter fachwerk stahl
0233 | girders | Steel lattice girder | Stahlgitterträger | Single horizontal steel lattice girder | Einzelner waagerechter Stahlgitterträger |
0067 | office_block | Office block on pyramid base | Bürohaus auf Pyramidensockel | Office block with cream window bands sitting on a blue stepped pyramid base with an entrance | Bürohaus mit cremefarbenen Fensterbändern auf blauem, gestuftem Pyramidensockel mit Eingang | pyramid pyramide base sockel
0071 | fence | Mesh fence with gate panel | Zaun mit Torfeld | Wire-mesh fence with a narrow gate panel in the middle | Maschendrahtzaun mit schmalem Torfeld in der Mitte | gate tor
0073 1365 | wall | Slanted riveted wall panel | Schräge genietete Wandplatte | Grey slanted panel with rivets along the edges, standing on the ground | Graue schräge Platte mit Nieten an den Rändern, auf dem Boden stehend | panel platte rivets nieten slanted schraeg
0074 | walkway | Long walkway with railing | Langer Steg mit Geländer | | | railing gelaender
0076 0203 0440 | bunker | Y-shaped low bunker | Y-förmiger flacher Bunker | Low concrete structure with three ribbed arms spreading out from a centre | Flacher Betonbau mit drei gerippten Armen, die von der Mitte ausgehen | y-shaped three arms star drei arme stern vent lueftung
0077 0224 | residential | Apartment block with green window grid | Wohnblock mit grünem Fensterraster | Tall block with a pale green grid of windows framed by white corner pillars | Hoher Block mit hellgrünem Fensterraster zwischen weißen Eckpfeilern | green gruen white weiss
0078 | residential | Triple apartment block | Dreifacher Wohnblock | Three wings with pale green window grids side by side under one flat roof | Drei Flügel mit hellgrünem Fensterraster nebeneinander unter einem Flachdach | green gruen triple dreifach
0079 0080 | office_tower | Tower with pyramid roof | Turm mit Pyramidendach | Square tower with cream window bands and a pointed pyramid roof on a ribbed base | Quadratischer Turm mit cremefarbenen Fensterbändern und spitzem Pyramidendach auf geripptem Sockel | pyramid pyramide roof dach cream creme
0081 0815 | stairs | Stairs with railing | Treppe mit Geländer | Straight flight of metal steps with a thin railing | Gerade Metalltreppe mit dünnem Geländer | railing gelaender metal metall
0082 0307 0378 0437 0939 | statue | Twisted column sculpture | Gedrehte Säulenskulptur | Twisted octagonal column with red and striped faces standing on a jagged rock base | Gedrehte achteckige Säule mit roten und gestreiften Flächen auf zackigem Felssockel | sculpture skulptur column saeule twisted gedreht rock fels abstract abstrakt art kunst
0083 0229 0940 | building | Stone pyramid | Steinpyramide | Pyramid clad in dark blue-grey stone tiles | Pyramide mit dunkelblaugrauen Steinplatten verkleidet | pyramid pyramide stone stein monument
0084 | pylon | Concrete post with angled lamp | Betonpfeiler mit schräger Lampe | Thick concrete post with an angled lamp housing on top | Dicker Betonpfeiler mit schrägem Lampengehäuse oben | lamp lampe light licht searchlight scheinwerfer post pfosten
0089 0838 | tower | Stacked octagonal tower | Gestapelter achteckiger Turm | Tower of stacked octagonal drums with a white window band and a hazard-striped top | Turm aus gestapelten achteckigen Trommeln mit weißem Fensterband und gelb-schwarz gestreifter Spitze | octagonal achteckig hazard warnstreifen yellow gelb
0090 0550 0551 0552 0553 0680 0681 0696 0771 0772 0774 0776 | wall | Sloped concrete wall | Schräge Betonmauer | Thick concrete wall segment with one sloped face | Dickes Betonmauerstück mit einer schrägen Seite | concrete beton barrier sperre
1049 1119 1232 0128 0129 | wall | Sloped concrete wall | Schräge Betonmauer | Thick concrete wall segment with one sloped face | Dickes Betonmauerstück mit einer schrägen Seite | concrete beton barrier sperre
0092 | crate | | | | |
0094 | road_bridge | | | | |
0095 0100 | walkway | Walkway with steps | Steg mit Treppe | Narrow walkway with a railing and a short flight of steps at one end | Schmaler Steg mit Geländer und kurzer Treppe an einem Ende | stairs steps treppe stufen railing gelaender
0099 | walkway | Walkway section with railings | Stegstück mit Geländer | Short straight walkway with railings on both sides | Kurzes gerades Stegstück mit Geländer auf beiden Seiten | railing gelaender
0096 0619 | office_tower | Dark glass tower on four feet | Dunkler Glasturm auf vier Füßen | Tall octagonal tower with a dark blue window grid, standing on four splayed feet | Hoher achteckiger Turm mit dunkelblauem Fensterraster auf vier gespreizten Füßen | glass glas dark dunkel octagonal achteckig feet fuesse
0098 0402 0118 0702 | statue | Statue: figure holding a red ball, with rays | Statue: Figur hält rote Kugel, mit Strahlen | Thin stick figure holding a red ball above its head, spiky rays fan out behind it | Dünne Strichfigur hält eine rote Kugel über dem Kopf, dahinter fächern spitze Strahlen auf | man person figure holds holding raises ball sphere globe orb red mann mensch figur haelt halten kugel ball globus rot strahlen sonne
0103 0108 | tech_building | Grey building with neon signs | Graues Gebäude mit Leuchtreklamen | Grey block with vertical neon kanji signs on the roof and wall | Grauer Block mit senkrechten Kanji-Leuchtreklamen auf Dach und Wand | neon sign schild leuchtreklame kanji
0104 | office_block | Long white block with window bands | Langer weißer Block mit Fensterbändern | Long, low white block with two continuous window bands | Langer, niedriger weißer Block mit zwei durchgehenden Fensterbändern | white weiss long lang
0105 0125 | shop | Shop with blue neon front | Laden mit blauer Leuchtfront | Blue-grey building with a glowing blue sign panel above the entrance | Blaugraues Gebäude mit leuchtend blauer Schildfläche über dem Eingang | neon blue blau sign schild storefront ladenfront
0106 | shop | Shop with red awning | Laden mit roter Markise | Grey building with a small red awning and shutters at street level | Graues Gebäude mit kleiner roter Markise und Rollläden im Erdgeschoss | awning markise red rot shutter rollladen
0107 | tech_building | Grey building with graffiti | Graues Gebäude mit Graffiti | Grey block, lower floor sprayed with graffiti | Grauer Block, Erdgeschoss mit Graffiti besprüht | graffiti
0109 | tech_building | Building with BULLFROG sign | Gebäude mit BULLFROG-Schild | Grey building with large white BULLFROG lettering on the side | Graues Gebäude mit großer weißer BULLFROG-Schrift an der Seite | bullfrog logo lettering schriftzug
0110 | tech_building | Building with hazard-striped panel | Gebäude mit Warnstreifenfläche | Grey building with a large yellow-black hazard-striped panel | Graues Gebäude mit großer gelb-schwarz gestreifter Warnfläche | hazard warnstreifen yellow gelb
0111 0112 | tech_building | | | | |
0113 | tech_building | Tech building with neon signs | Technikgebäude mit Leuchtschildern | Grey block with technical panelling, small green neon signs and light strips | Grauer Block mit technischer Verkleidung, kleinen grünen Leuchtschildern und Lichtleisten | neon sign schild
0114 | tech_building | Block with white light strips on brick base | Block mit weißen Lichtleisten auf Ziegelsockel | Grey block with tall white light strips, red brick ground floor | Grauer Block mit hohen weißen Lichtleisten, Erdgeschoss aus rotem Ziegel | brick ziegel light strips lichtleisten
0115 0260 | pylon | Spiked mast with yellow crossbar | Stachelmast mit gelbem Querbalken | Tall angular mast with spiky arms and a small yellow crossbar | Hoher kantiger Mast mit stacheligen Armen und kleinem gelbem Querbalken | spike stachel sculpture skulptur
0120 | asian_house | | | | |
0123 | temple | | | | |
0124 | neon_sign | Anime shop neon arch | Anime-Laden-Leuchtbogen | Red Japanese neon lettering (anime shop) hanging between two steel lattice towers | Rote japanische Leuchtschrift (Anime-Laden) zwischen zwei Stahlgittertürmen | anime japanese japanisch red rot arch bogen gate tor
0126 | bunker | Y-shaped low bunker | Y-förmiger flacher Bunker | Low concrete structure with three ribbed arms spreading out from a centre | Flacher Betonbau mit drei gerippten Armen, die von der Mitte ausgehen | y-shaped three arms star drei arme stern
0127 | industrial | Grey hall with curved roof | Graue Halle mit gewölbtem Dach | Grey hall with a rounded roof edge and a hazard stripe along the top | Graue Halle mit gerundeter Dachkante und Warnstreifen oben | curved gewoelbt hazard warnstreifen
0130 0132 0133 0135 0138 | wall | Sloped wall with ribbed top | Schräge Mauer mit geripptem Abschluss | Concrete wall segment with one sloped face and a ribbed top edge | Betonmauerstück mit schräger Seite und geripptem oberem Abschluss | concrete beton barrier sperre ribbed gerippt
0131 | fence | Red lattice cage | Roter Gitterkäfig | Octagonal enclosure of red steel lattice with hazard-striped rails | Achteckige Umzäunung aus rotem Stahlgitter mit gelb-schwarzen Handläufen | cage kaefig red rot octagonal achteckig hazard warnstreifen enclosure umzaeunung
0134 | gate | Pair of gate posts | Torpfostenpaar | Two concrete posts with glowing light bands, marking an entrance | Zwei Betonpfosten mit leuchtenden Lichtbändern an einer Einfahrt | posts pfosten entrance einfahrt light licht
0139 | tower | Small window tower | Kleiner Fensterturm | Small tower with rows of lit windows and a pointed cap | Kleiner Turm mit Reihen heller Fenster und spitzer Haube | windows fenster
0140 1204 | bunker | Y-shaped low bunker | Y-förmiger flacher Bunker | Low concrete structure with three ribbed arms spreading out from a centre | Flacher Betonbau mit drei gerippten Armen, die von der Mitte ausgehen | y-shaped three arms star drei arme stern
0143 | office_tower | Tower with pyramid roof | Turm mit Pyramidendach | Square tower with cream window bands and a pointed pyramid roof on a white ribbed base | Quadratischer Turm mit cremefarbenen Fensterbändern und spitzem Pyramidendach auf weißem geripptem Sockel | pyramid pyramide roof dach cream creme
0144 | office_block | Sloped block with lit window bands | Schräger Block mit Leuchtfensterbändern | Block whose sloping walls are covered in bands of lit green-white windows | Block mit schrägen Wänden voller Bänder aus hell leuchtenden grün-weißen Fenstern | sloped schraeg green gruen
0145 | pylon | Concrete pillar with light band | Betonpfeiler mit Lichtband | Tall concrete pillar with a glowing band near the top | Hoher Betonpfeiler mit leuchtendem Band nahe der Spitze | pillar pfeiler light licht
0146 | tech_building | Building with BULLFROG sign | Gebäude mit BULLFROG-Schild | Grey building with large white BULLFROG lettering on the side | Graues Gebäude mit großer weißer BULLFROG-Schrift an der Seite | bullfrog logo lettering schriftzug
0147 0148 0337 0361 0180 0335 0181 | ramp | Ramp with lit markings | Rampe mit Leuchtmarkierung | Sloped deck with yellow lit centre markings and small lights along the sides | Schräge Fahrbahn mit gelb leuchtender Mittelmarkierung und kleinen Lichtern an den Seiten | ramp rampe lights lichter yellow gelb landing landebahn
0158 | spire | Twisted spire with fence | Gedrehte Spitze mit Zaun | | | fence zaun
0159 0160 0162 0163 0164 1080 | fence | | | | |
0166 | stairs | Long stairway | Lange Treppe | Long straight stairway with railings on both sides | Lange gerade Treppe mit Geländer auf beiden Seiten | railing gelaender
0167 | platform | White canopy pavilion | Weißer Pavillon | Flat white roof on four pillars over a base slab, with a small box underneath | Flaches weißes Dach auf vier Säulen über einer Bodenplatte, darunter ein kleiner Kasten | canopy pavilion dach pavillon unterstand shelter
0168 | wall | White concrete block | Weißer Betonblock | Upright white concrete slab | Aufrechte weiße Betonplatte | white weiss slab platte
0169 | statue | Statue: spiky figure on pedestal | Statue: stachelige Figur auf Sockel | Thin figure with spiky rays standing on a white stone pedestal | Dünne Figur mit stacheligen Strahlen auf einem weißen Steinsockel | man person figure mann figur pedestal sockel
0170 | building | Dark stone hall | Dunkle Steinhalle | Large block clad in dark marbled stone, with an opening on one side | Großer Block mit dunklem, marmoriertem Stein verkleidet, an einer Seite offen | stone stein marble marmor cave hoehle
0171 | warehouse | Low hangar on hazard-striped feet | Flacher Hangar auf Warnstreifen-Füßen | Low flat building with a ribbed roof, standing on feet painted with hazard stripes | Flaches Gebäude mit geripptem Dach auf gelb-schwarz gestreiften Füßen | hazard warnstreifen hangar
0179 | pylon | T-shaped support pillar | T-förmiger Stützpfeiler | Concrete pillar with two side wings and a steel lattice head | Betonpfeiler mit zwei Seitenflügeln und Stahlgitterkopf | support stuetze lattice gitter
0182 | ramp | Dark sloped wedge | Dunkler schräger Keil | Dark metal block with one steep sloped face | Dunkler Metallblock mit einer steilen schrägen Seite | wedge keil
0281 | ramp | Dark sloped wedge | Dunkler schräger Keil | Dark metal block with one steep sloped face | Dunkler Metallblock mit einer steilen schrägen Seite | wedge keil
0188 | platform | Flat concrete slab | Flache Betonplatte | Thin flat slab lying on the ground | Dünne flache Platte am Boden | slab platte floor boden
0190 | shop | Shop with red kanji sign | Laden mit roter Kanji-Leuchtschrift | Dark building with a red neon kanji sign over the entrance and a white roof edge | Dunkles Gebäude mit roter Kanji-Leuchtschrift über dem Eingang und weißer Dachkante | kanji japanese japanisch neon red rot sign schild
0193 | statue | Crossed blade sculpture | Skulptur aus gekreuzten Klingen | Abstract sculpture of two crossed, angled metal blades | Abstrakte Skulptur aus zwei gekreuzten, schrägen Metallklingen | sculpture skulptur abstract abstrakt blades klingen metal metall art kunst
0195 0610 | office_tower | Office tower with red window bands | Bürohochhaus mit roten Fensterbändern | Square office tower, red and white window bands on every floor, white corner piers | Quadratisches Bürohochhaus, rot-weiße Fensterbänder auf jeder Etage, weiße Eckpfeiler | red rot
0199 | tech_building | | | | |
0200 | tech_building | Grey block on brick base | Grauer Block auf Ziegelsockel | Grey block with a red brick ground floor and a small sign | Grauer Block mit Erdgeschoss aus rotem Ziegel und kleinem Schild | brick ziegel
0201 0202 0270 | neon_sign | GOKURAKU neon arch | GOKURAKU-Leuchtbogen | Green GOKURAKU neon lettering on a bar between two steel lattice towers | Grüne GOKURAKU-Leuchtschrift auf einem Balken zwischen zwei Stahlgittertürmen | gokuraku green gruen arch bogen gate tor japanese japanisch
0204 0205 0222 0207 0209 0210 0219 | fence | White picket fence | Weißer Lattenzaun | Straight section of tall white picket fence with stepped pointed tops | Gerades Stück eines hohen weißen Lattenzauns mit gestuften spitzen Latten | picket white wood latten lattenzaun weiss holz gartenzaun
0208 0213 0214 0215 0216 0217 0218 0220 0221 0223 | fence_corner | White picket fence corner | Weiße Lattenzaun-Ecke | Bent section of tall white picket fence | Abgewinkeltes Stück eines hohen weißen Lattenzauns | picket white wood latten lattenzaun weiss holz gartenzaun
0225 | office_tower | Red-banded tower on four feet | Rot gestreifter Turm auf vier Füßen | Tall octagonal tower with red and white window bands on four splayed red feet | Hoher achteckiger Turm mit rot-weißen Fensterbändern auf vier gespreizten roten Füßen | red rot octagonal achteckig feet fuesse
0226 | office_tower | Tower with pyramid roof | Turm mit Pyramidendach | Square tower with cream window bands and a pointed pyramid roof on a ribbed base | Quadratischer Turm mit cremefarbenen Fensterbändern und spitzem Pyramidendach auf geripptem Sockel | pyramid pyramide roof dach cream creme
0227 | residential | Apartment block with pale window grid | Wohnblock mit hellem Fensterraster | Tall dark block with a grid of pale lit windows | Hoher dunkler Block mit einem Raster heller Fenster | windows fenster
0230 0232 0234 0235 0353 | girders | Collapsed steel lattice | Eingestürztes Stahlgerüst | Heap of fallen steel lattice girders | Haufen umgestürzter Stahlgitterträger | collapsed eingestuerzt
0355 0441 0231 | girders | Collapsed steel lattice | Eingestürztes Stahlgerüst | Heap of fallen steel lattice girders | Haufen umgestürzter Stahlgitterträger | collapsed eingestuerzt
0237 | tech_building | Block with white light strips | Block mit weißen Lichtleisten | Grey block with tall white light strips on the front | Grauer Block mit hohen weißen Lichtleisten an der Front | light strips lichtleisten
0238 0242 0275 | tech_building | | | | |
0239 | tech_building | Grey block with dark window slits | Grauer Block mit dunklen Fensterschlitzen | Grey block with tall dark window slits | Grauer Block mit hohen dunklen Fensterschlitzen | slits schlitze
0240 | tech_building | Building with pharmacy neon sign | Gebäude mit Apotheken-Leuchtschild | Grey building with a vertical neon sign showing a green cross and kanji (pharmacy) | Graues Gebäude mit senkrechtem Leuchtschild mit grünem Kreuz und Kanji (Apotheke) | pharmacy apotheke drugstore medicine medizin green cross gruenes kreuz kanji neon
0274 | building | Brick building with pharmacy sign | Ziegelgebäude mit Apothekenschild | Red brick block with a vertical neon sign showing a green cross and kanji | Roter Ziegelblock mit senkrechtem Leuchtschild mit grünem Kreuz und Kanji | brick ziegel red rot pharmacy apotheke green cross gruenes kreuz neon
0243 0301 | shop | Shop with blue neon front | Laden mit blauer Leuchtfront | Blue-grey building with a glowing blue sign panel above the entrance and a white roof edge | Blaugraues Gebäude mit leuchtend blauer Schildfläche über dem Eingang und weißer Dachkante | neon blue blau sign schild storefront ladenfront
0244 0296 | shop | Ammo shop with neon sign | Munitionsladen mit Leuchtschild | Grey building with a vertical blue AMMO neon sign and a hazard-striped wall | Graues Gebäude mit senkrechtem blauem AMMO-Leuchtschild und Warnstreifenwand | ammo ammunition weapons gun shop munition waffen waffenladen neon hazard warnstreifen
0245 0300 | building | Long low building | Langes flaches Gebäude | Long low building with small windows and a white-lit roof edge | Langes flaches Gebäude mit kleinen Fenstern und weiß leuchtender Dachkante | barracks baracke long lang
0266 0695 | building | Dark stone hall | Dunkle Steinhalle | Large block clad in dark marbled stone, with an opening on one side | Großer Block mit dunklem, marmoriertem Stein verkleidet, an einer Seite offen | stone stein marble marmor cave hoehle
0267 | shop | Shop with red kanji sign | Laden mit roter Kanji-Leuchtschrift | Dark building with a red neon kanji sign over the entrance and a white roof edge | Dunkles Gebäude mit roter Kanji-Leuchtschrift über dem Eingang und weißer Dachkante | kanji japanese japanisch neon red rot sign schild
0268 | tech_building | Plain grey block | Schlichter grauer Block | Plain grey block with a ledge around the lower floor | Schlichter grauer Block mit Sims um das Erdgeschoss | plain schlicht
0269 0271 | pylon | T-shaped support pillar | T-förmiger Stützpfeiler | Pillar with two angled side wings and a steel lattice head | Pfeiler mit zwei schrägen Seitenflügeln und Stahlgitterkopf | support stuetze lattice gitter
0272 | shop | Shop with BULLFROG sign and red awning | Laden mit BULLFROG-Schild und roter Markise | Small grey building with BULLFROG lettering, white light strips and a red awning | Kleines graues Gebäude mit BULLFROG-Schrift, weißen Lichtleisten und roter Markise | bullfrog awning markise red rot
0273 | shop | Shop with red awning | Laden mit roter Markise | Grey building with a small red awning and shutters at street level | Graues Gebäude mit kleiner roter Markise und Rollläden im Erdgeschoss | awning markise red rot shutter rollladen
0276 | gate | Gate frame with hazard post | Torrahmen mit Warnpfosten | White inverted-L frame next to a post with hazard stripes, like a barrier gate | Weißer umgekehrter L-Rahmen neben einem Pfosten mit Warnstreifen, wie eine Schranke | barrier schranke hazard warnstreifen frame rahmen
0277 | industrial | Hall with sloped roof and emblem | Halle mit Schrägdach und Emblem | Grey hall with steep sloped sides, a round emblem and a lit vertical stripe | Graue Halle mit steilen Schrägseiten, rundem Emblem und leuchtendem senkrechtem Streifen | emblem logo sloped schraeg
0278 0279 | ramp | Sloped ramp deck | Schräge Rampe | Long sloping deck rising from the ground, with low side rails | Lange, vom Boden ansteigende Fahrbahn mit niedrigen Seitengeländern | ramp rampe slope auffahrt
0290 | wall | Hazard-striped barrier | Warnstreifen-Absperrung | Long low barrier painted with yellow-black hazard stripes | Lange niedrige Absperrung mit gelb-schwarzen Warnstreifen | hazard warnstreifen yellow gelb black schwarz barrier absperrung
0291 0389 | warehouse | Small hall with skylights | Kleine Halle mit Oberlichtern | Small hall with a grid of skylights on the roof and buttresses at the corners | Kleine Halle mit Oberlichtern auf dem Dach und Stützpfeilern an den Ecken | skylights oberlichter
0294 0878 | asian_house | | | | |
0295 | tech_building | Building with red neon sign | Gebäude mit roter Leuchtschrift | Grey building with red Japanese neon lettering at street level | Graues Gebäude mit roter japanischer Leuchtschrift im Erdgeschoss | neon red rot japanese japanisch anime
0298 | building | Building on stilts | Gebäude auf Stelzen | Grey block raised on short legs with red-striped feet | Grauer Block auf kurzen Beinen mit rot gestreiften Füßen | stilts stelzen legs beine
0299 | office_block | Long white block with window bands | Langer weißer Block mit Fensterbändern | Long, low white block with two continuous window bands | Langer, niedriger weißer Block mit zwei durchgehenden Fensterbändern | white weiss long lang
0302 | shop | Low building with rooftop neon sign | Flachbau mit Leuchtschild auf dem Dach | Low grey building with a white roof edge and a neon sign standing on the roof | Flacher grauer Bau mit weißer Dachkante und Leuchtschild auf dem Dach | neon sign schild rooftop dach
0303 | building | Brick block with white light strips | Ziegelblock mit weißen Lichtleisten | Red brick block with tall white light strips on the front | Roter Ziegelblock mit hohen weißen Lichtleisten an der Front | brick ziegel red rot light strips lichtleisten
0304 | tech_building | Tech building with neon signs | Technikgebäude mit Leuchtschildern | Grey block with technical panelling, small green neon signs and light strips | Grauer Block mit technischer Verkleidung, kleinen grünen Leuchtschildern und Lichtleisten | neon sign schild
0305 0621 | tower | White tapered tower with spikes | Weißer spitz zulaufender Turm mit Stacheln | White tower narrowing towards the top, crowned with dark antenna spikes | Weißer, nach oben schmaler werdender Turm, oben mit dunklen Antennenstacheln | white weiss antenna antenne spikes stacheln tapered
0306 | building | Hall with hipped roof and window band | Halle mit Walmdach und Fensterband | Large hall with a hipped roof and a continuous band of windows | Große Halle mit Walmdach und durchgehendem Fensterband | hipped roof walmdach windows fenster
0309 | tower | Zig-zag stacked tower | Zickzack-Stapelturm | Tower of blue blocks stacked in a zig-zag, with red stripes | Turm aus blauen, im Zickzack gestapelten Blöcken mit roten Streifen | zigzag zickzack stacked gestapelt blue blau red rot
0311 | warehouse | Low hangar on hazard-striped feet | Flacher Hangar auf Warnstreifen-Füßen | Low flat building with a ribbed roof, standing on feet painted with hazard stripes | Flaches Gebäude mit geripptem Dach auf gelb-schwarz gestreiften Füßen | hazard warnstreifen hangar
0312 0734 | vent | Angled vent housing | Abgewinkeltes Lüftungsgehäuse | Angled metal duct housing with vents and yellow hazard stripes | Abgewinkeltes Metallgehäuse mit Lüftungsgittern und gelben Warnstreifen | duct kanal hazard warnstreifen
0314 | tech_building | Building with GOKURAKU neon sign | Gebäude mit GOKURAKU-Leuchtschild | Grey block on a brick base with a green GOKURAKU neon sign | Grauer Block auf Ziegelsockel mit grünem GOKURAKU-Leuchtschild | gokuraku green gruen neon brick ziegel
0315 | shop | Building with red kanji sign band | Gebäude mit rotem Kanji-Schriftband | Dark building with a red neon kanji band along the front | Dunkles Gebäude mit rotem Kanji-Leuchtband an der Front | kanji japanese japanisch neon red rot
1382 | building | Dark block with arched windows | Dunkler Block mit Bogenfenstern | Dark grey block with rows of tall arched window recesses | Dunkelgrauer Block mit Reihen hoher bogenförmiger Fensternischen | arched bogen windows fenster
0325 | tech_building | Block with light strips and pharmacy sign | Block mit Lichtleisten und Apothekenschild | Grey block with white light strips and a vertical neon sign with a green cross | Grauer Block mit weißen Lichtleisten und senkrechtem Leuchtschild mit grünem Kreuz | pharmacy apotheke green cross gruenes kreuz neon
0327 0336 0338 0339 0330 0333 0357 | ramp | Ramp with lit markings | Rampe mit Leuchtmarkierung | Sloped deck with yellow lit centre markings and small lights along the sides | Schräge Fahrbahn mit gelb leuchtender Mittelmarkierung und kleinen Lichtern an den Seiten | ramp rampe lights lichter yellow gelb landing landebahn
0329 | office_block | Long block with lit window bands | Langer Block mit Leuchtfensterbändern | Very long, low block covered in bands of lit windows | Sehr langer, flacher Block voller Bänder heller Fenster | long lang
0331 | office_tower | Twin towers with connecting wing | Zwillingstürme mit Verbindungsflügel | Two octagonal towers with lit window grids and pointed roofs, joined by a lower block | Zwei achteckige Türme mit hellem Fensterraster und spitzen Dächern, verbunden durch einen niedrigeren Block | twin zwillings towers tuerme octagonal achteckig pyramid pyramide
0332 | pylon | Dark stone pillar | Dunkler Steinpfeiler | Octagonal pillar of dark marbled stone | Achteckiger Pfeiler aus dunklem, marmoriertem Stein | stone stein marble marmor octagonal achteckig
0334 | bridge | Short bridge with hazard stripe | Kurze Brücke mit Warnstreifen | Short arched bridge deck with a hazard-striped edge | Kurzes gewölbtes Brückendeck mit Warnstreifen an der Kante | hazard warnstreifen arch bogen
0340 0341 | office_tower | Red-banded tower on four feet | Rot gestreifter Turm auf vier Füßen | Tall octagonal tower with red and white window bands on four splayed red feet | Hoher achteckiger Turm mit rot-weißen Fensterbändern auf vier gespreizten roten Füßen | red rot octagonal achteckig feet fuesse
0342 0343 0344 | office_tower | Tower with pyramid roof | Turm mit Pyramidendach | Square tower with cream window bands and a pointed pyramid roof on a ribbed base | Quadratischer Turm mit cremefarbenen Fensterbändern und spitzem Pyramidendach auf geripptem Sockel | pyramid pyramide roof dach cream creme
0347 | office_block | Curved block with window bands | Geschwungener Block mit Fensterbändern | Crescent-shaped block with cream window bands on a red base | Sichelförmiger Block mit cremefarbenen Fensterbändern auf rotem Sockel | curved geschwungen crescent sichel red rot
0348 | building | Long white building | Langes weißes Gebäude | Long low white building with small windows and a lit roof edge | Langes flaches weißes Gebäude mit kleinen Fenstern und heller Dachkante | white weiss long lang
0349 | temple | | | | |
0350 | building | Plain brick block | Schlichter Ziegelblock | Plain block of red brick with a ledge | Schlichter Block aus rotem Ziegel mit Sims | brick ziegel red rot
0351 | building | Blue building with white roof edge | Blaues Gebäude mit weißer Dachkante | Blue-grey block with a glowing white roof edge | Blaugrauer Block mit leuchtend weißer Dachkante | blue blau white weiss
0352 | girders | Collapsed steel lattice | Eingestürztes Stahlgerüst | Heap of fallen steel lattice girders | Haufen umgestürzter Stahlgitterträger | collapsed eingestuerzt
0354 | girders | Collapsed steel lattice | Eingestürztes Stahlgerüst | Heap of fallen steel lattice girders | Haufen umgestürzter Stahlgitterträger | collapsed eingestuerzt
0434 | girders | Steel lattice scaffold | Stahlgitter-Gerüst | Unfinished frame of steel lattice columns and beams | Unfertiges Gerüst aus Stahlgitterstützen und -trägern | scaffold geruest frame rahmen construction baustelle
0356 | wall | Long white barrier wall | Lange weiße Sperrmauer | Very long, low white wall with light panels | Sehr lange, niedrige weiße Mauer mit Leuchtfeldern | white weiss long lang
0358 | ramp | Ramp on lattice support | Rampe auf Gitterstütze | Sloped deck with lights, carried by a steel lattice support | Schräge Fahrbahn mit Lichtern auf einer Stahlgitterstütze | lattice gitter lights lichter landing
0359 | prop | Thin flat strip | Dünner flacher Streifen | Very thin flat strip lying almost flat (barely visible) | Sehr dünner, fast flach liegender Streifen (kaum sichtbar) | strip streifen
0360 | platform | Triangular slab | Dreieckige Platte | Sloped triangular plate | Schräge dreieckige Platte | triangle dreieck slab platte
0362 0363 | girders | Crossed steel beams | Gekreuzte Stahlträger | Flat X-shaped arrangement of thin steel beams | Flache X-förmige Anordnung dünner Stahlträger | cross kreuz beams traeger
0364 | ramp | Ramp with lit markings | Rampe mit Leuchtmarkierung | Sloped deck with yellow lit centre markings and small lights along the sides | Schräge Fahrbahn mit gelb leuchtender Mittelmarkierung und kleinen Lichtern an den Seiten | ramp rampe lights lichter yellow gelb landing landebahn
0375 | walkway | Walkway section with railings | Stegstück mit Geländer | Straight walkway with railings on both sides | Gerades Stegstück mit Geländer auf beiden Seiten | railing gelaender
0376 | temple | | | | |
0377 0381 0382 0534 0390 0391 0392 0393 0404 | walkway | Arched footbridge | Gewölbte Fußgängerbrücke | Narrow arched footbridge with ribbed steel side rails | Schmale gewölbte Fußgängerbrücke mit gerippten Stahlseitenwänden | footbridge fussgaengerbruecke bridge bruecke arch bogen
0386 | gate | Gate frame with hazard post | Torrahmen mit Warnpfosten | White inverted-L frame next to a post with hazard stripes, like a barrier gate | Weißer umgekehrter L-Rahmen neben einem Pfosten mit Warnstreifen, wie eine Schranke | barrier schranke hazard warnstreifen frame rahmen
0387 0730 | tower | Stacked octagonal tower with hazard stripes | Achteckiger Stapelturm mit Warnstreifen | Tower of stacked octagonal drums ringed with yellow-black hazard stripes | Turm aus gestapelten achteckigen Trommeln mit gelb-schwarzen Warnstreifen | octagonal achteckig hazard warnstreifen yellow gelb
0388 | tower | White tapered tower with spikes | Weißer spitz zulaufender Turm mit Stacheln | White tower narrowing towards the top, crowned with dark antenna spikes | Weißer, nach oben schmaler werdender Turm, oben mit dunklen Antennenstacheln | white weiss antenna antenne spikes stacheln tapered
1305 1307 | ramp | Ramp with ribbed railings | Rampe mit gerippten Seitenwänden | Sloping walkway with ribbed steel side rails | Ansteigender Steg mit gerippten Stahlseitenwänden | footbridge steg slope schraege
0394 0403 0410 0411 | platform | Low dark platform block | Flacher dunkler Plattformblock | Low, flat dark metal block with panel lines | Flacher dunkler Metallblock mit Plattenfugen | block platform podest
0395 | building | Long low building with glass front | Langer Flachbau mit Glasfront | Long low building with glazed ends | Langer flacher Bau mit verglasten Enden | glass glas bus stop haltestelle
0396 1013 1014 | debris | Broken concrete chunk | Betonbrocken | Large broken piece of grey concrete | Großer zerbrochener Brocken aus grauem Beton | rubble truemmer concrete beton chunk brocken rock fels
0397 | tech_building | Building with BULLFROG sign | Gebäude mit BULLFROG-Schild | Grey building with large white BULLFROG lettering on the side | Graues Gebäude mit großer weißer BULLFROG-Schrift an der Seite | bullfrog logo lettering schriftzug
0398 | tech_building | Building with blue neon sign | Gebäude mit blauem Leuchtschild | Blue-grey block with a vertical blue neon sign | Blaugrauer Block mit senkrechtem blauem Leuchtschild | neon blue blau sign schild
0399 | tech_building | Building with pharmacy neon sign | Gebäude mit Apotheken-Leuchtschild | Grey block on a brick base with a vertical neon sign showing a green cross and kanji | Grauer Block auf Ziegelsockel mit senkrechtem Leuchtschild mit grünem Kreuz und Kanji | pharmacy apotheke green cross gruenes kreuz kanji neon brick ziegel
0400 | tech_building | Building with GOKURAKU signs | Gebäude mit GOKURAKU-Schildern | Grey block with two green GOKURAKU neon signs on the corner | Grauer Block mit zwei grünen GOKURAKU-Leuchtschildern an der Ecke | gokuraku green gruen neon sign schild
0401 0424 1061 | building | Dark hall with white roof edge | Dunkle Halle mit weißer Dachkante | Dark riveted block with a glowing white roof edge | Dunkler genieteter Block mit leuchtend weißer Dachkante | dark dunkel white weiss
0425 | building | Blue hall with white roof edge | Blaue Halle mit weißer Dachkante | Blue riveted block with a glowing white roof edge | Blauer genieteter Block mit leuchtend weißer Dachkante | blue blau white weiss
0406 | wall | Curved ribbed wall | Gebogene gerippte Mauer | Low arc of ribbed wall with a small octagonal post | Niedriger Bogen aus gerippter Mauer mit kleinem achteckigem Pfosten | curved gebogen arc bogen
0407 | walkway | Arched footbridge | Gewölbte Fußgängerbrücke | Narrow arched footbridge with ribbed steel side rails | Schmale gewölbte Fußgängerbrücke mit gerippten Stahlseitenwänden | footbridge fussgaengerbruecke bridge bruecke arch bogen
0408 | building | Dark stone hall | Dunkle Steinhalle | Large block clad in dark marbled stone | Großer Block mit dunklem, marmoriertem Stein verkleidet | stone stein marble marmor
0409 0412 | pylon | T-shaped support pillar on base | T-förmiger Stützpfeiler auf Sockel | Pillar with two angled side wings and a steel lattice head on a square base | Pfeiler mit zwei schrägen Seitenflügeln und Stahlgitterkopf auf quadratischem Sockel | support stuetze lattice gitter
0419 | vehicle | Parked grey hover car | Geparkter grauer Schwebewagen | Sleek grey hover car with green lights at the back | Schnittiger grauer Schwebewagen mit grünen Lichtern hinten | grey grau
0446 | vehicle | Parked dark hover car | Geparkter dunkler Schwebewagen | Dark angular hover car | Dunkler kantiger Schwebewagen | dark dunkel
0423 | vehicle | Parked yellow hover taxi | Geparktes gelbes Schwebetaxi | Yellow hover taxi with a striped roof | Gelbes Schwebetaxi mit gestreiftem Dach | taxi cab yellow gelb
0421 0422 | wreck | | | | |
0420 | building | Oval tiered hall | Ovale Stufenhalle | Large oval building of stacked red tiers with window bands, like a stadium | Großer ovaler Bau aus gestapelten roten Stufen mit Fensterbändern, wie ein Stadion | oval stadium stadion arena red rot tiers stufen
0426 | wall | Red-striped barrier | Rot gestreifte Absperrung | Barrier panel with red diagonal stripes between two posts | Absperrtafel mit roten Schrägstreifen zwischen zwei Pfosten | barrier absperrung red rot stripes streifen roadblock strassensperre
0427 | office_block | Stepped block with red window bands | Gestufter Block mit roten Fensterbändern | Block whose upper floors step outwards, with red and white window bands | Block, dessen obere Etagen nach außen stufen, mit rot-weißen Fensterbändern | red rot stepped gestuft
0432 1417 | girders | Steel lattice frame | Stahlgitter-Rahmen | Open frame of steel lattice columns and beams | Offener Rahmen aus Stahlgitterstützen und -trägern | scaffold geruest frame rahmen construction baustelle
0435 | statue | Statue: figure holding a red ball, with rays | Statue: Figur hält rote Kugel, mit Strahlen | Thin stick figure holding a red ball above its head, spiky rays fan out behind it | Dünne Strichfigur hält eine rote Kugel über dem Kopf, dahinter fächern spitze Strahlen auf | man person figure holds holding raises ball sphere globe orb red mann mensch figur haelt halten kugel ball globus rot strahlen sonne
0436 | building | Stepped brick block with window bands | Gestufter Ziegelblock mit Fensterbändern | Long red brick block stepping up in tiers, with white window strips | Langer roter Ziegelblock in Stufen, mit weißen Fensterstreifen | brick ziegel red rot stepped gestuft
0438 | stairs | Steel stair platform | Stahltreppen-Plattform | Platforms on steel lattice legs connected by stairs with ribbed rails | Plattformen auf Stahlgitterbeinen, verbunden durch Treppen mit gerippten Geländern | platform plattform scaffold geruest
0439 0777 | office_block | Office block on pyramid base | Bürohaus auf Pyramidensockel | Office block with pink and white window bands on a blue stepped pyramid base with an entrance | Bürohaus mit rosa-weißen Fensterbändern auf blauem, gestuftem Pyramidensockel mit Eingang | pyramid pyramide base sockel pink rosa
0443 | gate | Gate frame with hazard post | Torrahmen mit Warnpfosten | White inverted-L frame next to a post with hazard stripes, like a barrier gate | Weißer umgekehrter L-Rahmen neben einem Pfosten mit Warnstreifen, wie eine Schranke | barrier schranke hazard warnstreifen frame rahmen
0444 | pylon | Tall concrete column | Hohe Betonsäule | Tall, thin square concrete column | Hohe, dünne quadratische Betonsäule | column saeule concrete beton
0445 | tank | Octagonal riveted drum | Achteckige genietete Trommel | Low octagonal building of dark riveted metal | Niedriger achteckiger Bau aus dunklem genietetem Metall | octagonal achteckig riveted genietet drum trommel
0448 | building | Hall with hipped roof and window band | Halle mit Walmdach und Fensterband | Large hall with a hipped roof, skylights and a continuous band of windows | Große Halle mit Walmdach, Oberlichtern und durchgehendem Fensterband | hipped roof walmdach windows fenster skylights oberlichter
0449 0456 0457 0462 0477 0482 | shelter | C-shaped shelter | C-förmiger Unterstand | | |
0483 0514 | shelter | C-shaped shelter | C-förmiger Unterstand | | |
0451 0455 0459 0460 0468 0479 0490 0504 0476 0489 0494 | wall | Tall metal wall panel | Hohe Metallwandplatte | Tall, flat panel of grey metal plating | Hohe, flache Platte aus grauem Metallblech | panel platte metal metall plating blech
0505 0469 0478 0488 0493 | wall | Tall metal wall corner | Hohe Metallwand-Ecke | Two tall metal wall panels meeting at an angle | Zwei hohe Metallwandplatten, die im Winkel zusammenstoßen | corner ecke panel platte metal metall
0491 0492 0495 | wall | Thin wall strip | Dünner Wandstreifen | Very thin wall piece, almost invisible from most angles | Sehr dünnes Wandstück, aus den meisten Blickwinkeln kaum sichtbar | thin duenn
0452 0466 0467 0506 | tube | Octagonal tunnel ring with glass tube | Achteckiger Tunnelring mit Glasröhre | Heavy octagonal metal ring with blue lights, joined to a short glass tube | Schwerer achteckiger Metallring mit blauen Lichtern, verbunden mit kurzer Glasröhre | tunnel ring octagonal achteckig connector verbinder
0453 | platform | Hexagonal white platform | Sechseckige weiße Plattform | Low hexagonal white platform | Niedrige sechseckige weiße Plattform | hexagon sechseck white weiss
0454 | building | Octagonal booth | Achteckige Kabine | Small octagonal blue booth with a door | Kleine achteckige blaue Kabine mit Tür | booth kabine kiosk door tuer blue blau
0461 0473 | pylon | Tall thin pillar | Hohe dünne Säule | Tall, thin square pillar | Hohe, dünne quadratische Säule | pillar saeule column
0463 | dome | Glass dome enclosure with central column | Glaskuppel-Umfassung mit Mittelsäule | Round enclosure of glass grid panels around a column with hazard stripes | Runde Umfassung aus Glasrasterplatten um eine Säule mit Warnstreifen | glass glas enclosure umfassung hazard warnstreifen column saeule
0464 | dome | Glass dome floor with post | Glaskuppel-Boden mit Pfosten | Flat round floor of glass grid panels with a small post in the middle | Flacher runder Boden aus Glasrasterplatten mit kleinem Pfosten in der Mitte | glass glas floor boden round rund
0470 | wall | Curved metal wall ring | Gebogener Metallwandring | Part of a large circular metal wall with a band of lights | Teil einer großen runden Metallwand mit Lichtband | curved gebogen circular rund ring
0471 | wall | Curved blue glass panel | Gebogene blaue Glaswand | Curved panel of blue glass, a segment of a cylinder | Gebogene Platte aus blauem Glas, ein Zylinderausschnitt | glass glas blue blau curved gebogen
0472 0475 | dome | Glass dome | Glaskuppel | Large round building of glass grid panels with a domed top and a short mast | Großer runder Bau aus Glasrasterplatten mit Kuppeldach und kurzem Mast | glass glas round rund cylinder zylinder
0474 | platform | Large octagonal platform | Große achteckige Plattform | Wide, low octagonal platform with vents around the edge | Breite, niedrige achteckige Plattform mit Lüftungsschlitzen am Rand | octagonal achteckig lid deckel vents lueftung
0480 0515 | wall | Broken glass grid panel | Zerbrochene Glasrasterplatte | Remains of a glass grid panel, only a few bars left | Reste einer Glasrasterplatte, nur ein paar Streben übrig | broken kaputt glass glas grid raster
0481 | wall | Glass grid panel | Glasrasterplatte | Flat panel of blue glass grid | Flache Platte aus blauem Glasraster | glass glas grid raster blue blau
0484 0486 0485 0487 | wall | Blue glass wall panel | Blaue Glaswandplatte | Flat panel of tinted blue glass | Flache Platte aus blau getöntem Glas | glass glas blue blau panel platte
0496 | wall | Walled enclosure with green floor | Ummauerter Hof mit grünem Boden | Octagonal ring of ribbed walls around a patch of greenery | Achteckiger Ring aus gerippten Mauern um eine Grünfläche | enclosure hof garden garten green gruen octagonal achteckig
0497 | landing_pad | Round stepped platform | Runde Stufenplattform | Wide octagonal platform made of concentric steps | Breite achteckige Plattform aus konzentrischen Stufen | round rund octagonal achteckig steps stufen
0499 | vehicle | White space shuttle | Weißes Raumschiff | Sleek white shuttle craft with swept-back wings | Schnittiges weißes Raumschiff mit gepfeilten Flügeln | shuttle spaceship spacecraft raumschiff raumfaehre white weiss aircraft flugzeug
0500 | girders | Red steel lattice drum | Rote Stahlgittertrommel | Large lying cylinder of red steel lattice with hazard-striped rings | Großer liegender Zylinder aus rotem Stahlgitter mit gelb-schwarzen Ringen | red rot cylinder zylinder cage kaefig hazard warnstreifen
0502 | container | Blue cargo crate | Blaue Frachtkiste | Cube-shaped blue ribbed cargo crate | Würfelförmige blaue geriffelte Frachtkiste | blue blau crate kiste
0503 | container | Red striped crate | Rot gestreifte Kiste | Cube-shaped red crate with white diagonal stripes | Würfelförmige rote Kiste mit weißen Schrägstreifen | red rot crate kiste stripes streifen
0511 | container | Dark riveted crate | Dunkle genietete Kiste | Cube-shaped dark metal crate with rivets | Würfelförmige dunkle Metallkiste mit Nieten | dark dunkel crate kiste riveted genietet
0507 0509 0510 | house | Small hut with curved roof | Kleine Hütte mit gewölbtem Dach | Small grey hut with a rounded roof | Kleine graue Hütte mit gerundetem Dach | hut huette barracks baracke curved gewoelbt
0508 0512 | dome | Glass dome | Glaskuppel | Large round building of glass grid panels with a domed top | Großer runder Bau aus Glasrasterplatten mit Kuppeldach | glass glas round rund cylinder zylinder
0517 0518 | wall | Louvre slat panel | Lamellenwand | Panel of horizontal metal slats | Wand aus waagerechten Metalllamellen | louvre lamellen slats vent lueftung
0519 | wall | Broken louvre panel | Zerbrochene Lamellenwand | Remains of a slatted metal panel | Reste einer Lamellenwand aus Metall | broken kaputt louvre lamellen
0520 | girders | Long steel bar | Lange Stahlstange | Very long thin steel bar | Sehr lange dünne Stahlstange | bar stange beam traeger long lang
0522 | wall | Curved glass grid wall | Gebogene Glasrasterwand | Part of a round wall of blue glass grid panels | Teil einer runden Wand aus blauen Glasrasterplatten | glass glas grid raster curved gebogen
0531 | wall | Walled compound | Ummauertes Gelände | Large rectangular enclosure of thick crenellated walls with gatehouses | Großes rechteckiges Gelände aus dicken, zinnenbewehrten Mauern mit Torhäusern | fortress festung compound gelaende castle burg walls mauern crenellated zinnen
0532 0533 0766 | building | Octagonal hall with glass dome roof | Achteckige Halle mit Glaskuppeldach | Dark octagonal building topped with a shallow glass dome | Dunkler achteckiger Bau mit flacher Glaskuppel | octagonal achteckig dome kuppel glass glas
0535 | office_block | Office block with yellow window bands | Bürogebäude mit gelben Fensterbändern | Block with continuous yellow window bands and a grey flat roof | Block mit durchgehenden gelben Fensterbändern und grauem Flachdach | yellow gelb
0536 | warehouse | Low hangar on hazard-striped feet | Flacher Hangar auf Warnstreifen-Füßen | Low flat building with a ribbed roof, standing on feet painted with hazard stripes | Flaches Gebäude mit geripptem Dach auf gelb-schwarz gestreiften Füßen | hazard warnstreifen hangar
0537 0795 | hospital | Clinic with green cross | Klinik mit grünem Kreuz | Stacked green blocks on a white splayed base marked with a green cross | Gestapelte grüne Blöcke auf weißem, gespreiztem Sockel mit grünem Kreuz | green gruen white weiss
0538 | office_block | Block with slanted window roof | Block mit schrägem Fensterdach | Block whose upper part slopes back, covered in lit window bands | Block, dessen oberer Teil schräg zurückspringt, voller heller Fensterbänder | sloped schraeg windows fenster
0539 | shop | Building with AMMO neon sign | Gebäude mit AMMO-Leuchtschild | Grey building with a vertical blue AMMO neon sign | Graues Gebäude mit senkrechtem blauem AMMO-Leuchtschild | ammo ammunition weapons munition waffen neon
0540 | building | Low dark building | Niedriges dunkles Gebäude | Low dark block with a red-and-white door | Niedriger dunkler Block mit rot-weißer Tür | dark dunkel low niedrig
0541 | landing_pad | Medical landing pad | Sanitäts-Landeplatz | White sloped landing pad with hazard stripes and a green cross | Weiße schräge Landeplattform mit Warnstreifen und grünem Kreuz | medical sanitaet green cross gruenes kreuz hazard warnstreifen ambulance krankenwagen
0543 0568 0631 0790 | sign_board | Light grey signboard on stand | Hellgraue Tafel auf Gestell | Slanted light grey board on steel lattice legs | Schräge hellgraue Tafel auf Stahlgitterbeinen |
0544 | shop | Shop with blue neon front | Laden mit blauer Leuchtfront | Blue-grey building with a glowing blue sign panel above the entrance and a white roof edge | Blaugraues Gebäude mit leuchtend blauer Schildfläche über dem Eingang und weißer Dachkante | neon blue blau sign schild storefront ladenfront
0545 | tower | Stacked octagonal tower with hazard stripes | Achteckiger Stapelturm mit Warnstreifen | Tower of stacked octagonal drums ringed with yellow-black hazard stripes | Turm aus gestapelten achteckigen Trommeln mit gelb-schwarzen Warnstreifen | octagonal achteckig hazard warnstreifen yellow gelb
0546 0556 | bunker | Low bunker with hazard stripes | Flacher Bunker mit Warnstreifen | Low bunker with sloped sides, a lit entrance and yellow-black hazard stripes on the corners | Flacher Bunker mit schrägen Seiten, beleuchtetem Eingang und gelb-schwarzen Warnstreifen an den Ecken | hazard warnstreifen entrance eingang
0547 0563 | pylon | Slanted concrete monolith | Schräger Betonmonolith | Tall concrete block with one leaning face and a light slit on top | Hoher Betonblock mit einer schrägen Seite und Lichtschlitz oben | monolith slanted schraeg
0548 | tower | Spiked shrine tower | Stacheliger Schreinturm | Small white tower with a fan emblem, surrounded by tall spikes on a hazard-striped base | Kleiner weißer Turm mit Ventilator-Emblem, umgeben von hohen Stacheln auf gelb-schwarzem Sockel | shrine schrein spikes stacheln fan ventilator emblem hazard warnstreifen
0549 1048 1050 1051 1101 | pylon | Tapered pillar with lit cap | Verjüngter Pfeiler mit Leuchtkappe | Tapered concrete pillar with small windows and a glowing band under its cap | Nach oben schmaler werdender Betonpfeiler mit kleinen Fenstern und Leuchtband unter der Kappe | watchtower wachturm pillar pfeiler light licht
0554 | wall | Sloped concrete wall | Schräge Betonmauer | Thick concrete wall segment with one sloped face | Dickes Betonmauerstück mit einer schrägen Seite | concrete beton barrier sperre
0555 0923 1435 | tank | Radioactive storage tank | Radioaktiver Speichertank | Octagonal white tank with a yellow radiation warning sign | Achteckiger weißer Tank mit gelbem Strahlenwarnzeichen | radioactive nuclear radiation hazard radioaktiv atom strahlung warnung white weiss
0557 0689 0880 | asian_house | | | | |
0558 0877 | building | Blue block with glass corner | Blauer Block mit Glasecke | Dark blue block with a glazed corner section | Dunkelblauer Block mit verglastem Eckteil | blue blau glass glas
0559 | office_block | Double block with sloped window bands | Doppelblock mit schrägen Fensterbändern | Two long blocks side by side, their sloping walls covered in lit window bands | Zwei lange Blöcke nebeneinander, die schrägen Wände voller heller Fensterbänder | double doppel sloped schraeg
0560 | building | Platform building with stairs | Plattformbau mit Treppe | Raised flat building with an outside staircase leading up | Erhöhter flacher Bau mit Außentreppe | stairs treppe platform plattform
0562 | warehouse | Low hangar on hazard-striped feet | Flacher Hangar auf Warnstreifen-Füßen | Low flat building with a ribbed roof, standing on feet painted with hazard stripes | Flaches Gebäude mit geripptem Dach auf gelb-schwarz gestreiften Füßen | hazard warnstreifen hangar
0565 | office_tower | Tower with pyramid roof | Turm mit Pyramidendach | Square tower with cream window bands and a pointed pyramid roof on a ribbed base | Quadratischer Turm mit cremefarbenen Fensterbändern und spitzem Pyramidendach auf geripptem Sockel | pyramid pyramide roof dach cream creme
0566 | statue | Zig-zag stone sculpture | Zickzack-Steinskulptur | Twisting zig-zag sculpture of dark marbled stone | Gewundene Zickzack-Skulptur aus dunklem, marmoriertem Stein | sculpture skulptur zigzag zickzack stone stein abstract abstrakt
0567 0575 | statue | Twisted column sculpture | Gedrehte Säulenskulptur | Twisted octagonal column with red and striped faces standing on a jagged rock base | Gedrehte achteckige Säule mit roten und gestreiften Flächen auf zackigem Felssockel | sculpture skulptur column saeule twisted gedreht rock fels abstract abstrakt art kunst
0570 | building | Building complex | Gebäudekomplex | Group of several low halls with tiled roofs joined together | Gruppe mehrerer flacher Hallen mit Ziegeldächern, miteinander verbunden | complex komplex group gruppe halls hallen
0571 | building | Long low building | Langes flaches Gebäude | Long low building with small windows and a white-lit roof edge | Langes flaches Gebäude mit kleinen Fenstern und weiß leuchtender Dachkante | barracks baracke long lang
0572 0713 | ruin | Ruined stepped block | Zerstörter Stufenblock | Long stepped block with window strips, walls cracked and blackened | Langer gestufter Block mit Fensterstreifen, Wände gerissen und geschwärzt | stepped gestuft cracked rissig
0573 | tech_building | Block with white light strips on brick base | Block mit weißen Lichtleisten auf Ziegelsockel | Grey block with tall white light strips, red brick ground floor | Grauer Block mit hohen weißen Lichtleisten, Erdgeschoss aus rotem Ziegel | brick ziegel light strips lichtleisten
0574 | office_tower | Red-banded tower on four feet | Rot gestreifter Turm auf vier Füßen | Tall octagonal tower with red and white window bands on four splayed feet | Hoher achteckiger Turm mit rot-weißen Fensterbändern auf vier gespreizten Füßen | red rot octagonal achteckig feet fuesse
0576 0577 0685 0698 0814 0819 0836 0837 0848 0850 0852 0855 1222 1223 | wall | Sloped concrete wall | Schräge Betonmauer | Thick concrete wall segment with one sloped face | Dickes Betonmauerstück mit einer schrägen Seite | concrete beton barrier sperre
0578 | chimney | Cooling tower | Kühlturm | Tall octagonal tower flaring out towards the bottom, like a cooling tower | Hoher achteckiger Turm, der sich nach unten weitet, wie ein Kühlturm | cooling tower kuehlturm power plant kraftwerk
0579 0922 0580 0590 | industrial | Hall with sloped roof and emblem | Halle mit Schrägdach und Emblem | Grey hall with steep sloped sides, a round emblem, a ribbed stripe and hazard stripes along the top | Graue Halle mit steilen Schrägseiten, rundem Emblem, geripptem Streifen und Warnstreifen oben | emblem logo sloped schraeg hazard warnstreifen
0581 | industrial | Machine block with pyramid top | Maschinenblock mit Pyramidenaufsatz | Block with a ribbed pyramid top, lattice frames and hazard-striped corners | Block mit geripptem Pyramidenaufsatz, Gitterrahmen und gelb-schwarzen Ecken | machine maschine pyramid pyramide hazard warnstreifen
0582 0585 | warehouse | Low hangar on hazard-striped feet | Flacher Hangar auf Warnstreifen-Füßen | Low flat building with a ribbed roof, standing on feet painted with hazard stripes | Flaches Gebäude mit geripptem Dach auf gelb-schwarz gestreiften Füßen | hazard warnstreifen hangar
0584 | building | Dark stone hall | Dunkle Steinhalle | Large block clad in dark marbled stone, with an opening on one side | Großer Block mit dunklem, marmoriertem Stein verkleidet, an einer Seite offen | stone stein marble marmor
0586 | industrial | Blue riveted hall | Blaue genietete Halle | Blue riveted hall with steep sloped sides | Blaue genietete Halle mit steilen Schrägseiten | blue blau riveted genietet
0587 | gate | Dark gate frame | Dunkler Torrahmen | Dark metal inverted-L frame next to a panelled post | Dunkler umgekehrter L-Rahmen aus Metall neben einem verkleideten Pfosten | frame rahmen barrier schranke
0588 | fence | Red lattice cage | Roter Gitterkäfig | Octagonal enclosure of red steel lattice with hazard-striped rails | Achteckige Umzäunung aus rotem Stahlgitter mit gelb-schwarzen Handläufen | cage kaefig red rot octagonal achteckig hazard warnstreifen enclosure umzaeunung
0589 | fence | Red lattice cage with post | Roter Gitterkäfig mit Pfosten | Octagonal red lattice enclosure around a tall dark post | Achteckige rote Gitterumzäunung um einen hohen dunklen Pfosten | cage kaefig red rot post pfosten
0592 | warehouse | Warehouse with skylights | Lagerhalle mit Oberlichtern | Broad hall with rows of skylights on the roof and buttresses at the corners | Breite Halle mit Reihen von Oberlichtern auf dem Dach und Stützpfeilern an den Ecken | skylights oberlichter
0598 0843 | platform | Hexagonal white block | Sechseckiger weißer Block | Low hexagonal white block | Niedriger sechseckiger weißer Block | hexagon sechseck white weiss
0599 | building | Dark octagonal booth | Dunkle achteckige Kabine | Small dark octagonal booth with panelled walls | Kleine dunkle achteckige Kabine mit verkleideten Wänden | booth kabine kiosk octagonal achteckig
0600 0611 0693 | office_tower | Tower with lit window columns on four feet | Turm mit Leuchtfenstersäulen auf vier Füßen | Tall octagonal tower with columns of lit windows, standing on four splayed feet | Hoher achteckiger Turm mit Säulen heller Fenster, auf vier gespreizten Füßen | octagonal achteckig feet fuesse
0602 0674 | office_block | Office block with pale window bands | Bürogebäude mit hellen Fensterbändern | Block with continuous pale green-white window bands and a grey flat roof | Block mit durchgehenden hellen grün-weißen Fensterbändern und grauem Flachdach |
0603 | warehouse | Low hangar with entrance ramps | Flacher Hangar mit Zufahrtsrampen | Low flat building with a ribbed roof and ramps leading to its entrances | Flaches Gebäude mit geripptem Dach und Rampen zu den Eingängen | ramps rampen hangar
0604 | industrial | Blue riveted hall | Blaue genietete Halle | Blue riveted hall with steep sloped sides | Blaue genietete Halle mit steilen Schrägseiten | blue blau riveted genietet
0605 | industrial | Machine block with pyramid top | Maschinenblock mit Pyramidenaufsatz | Block with a ribbed pyramid top, lattice frames and hazard-striped corners | Block mit geripptem Pyramidenaufsatz, Gitterrahmen und gelb-schwarzen Ecken | machine maschine pyramid pyramide hazard warnstreifen
0606 0608 0752 | building | Long low building | Langes flaches Gebäude | Long low white building with small windows and a lit roof edge | Langes flaches weißes Gebäude mit kleinen Fenstern und heller Dachkante | barracks baracke long lang white weiss
0609 | platform | Low dark basin | Flaches dunkles Becken | Long shallow dark trough with low rims | Langes flaches dunkles Becken mit niedrigem Rand | basin becken trough wanne
0612 0625 | fence | Red lattice cage around tank | Roter Gitterkäfig um Tank | Octagonal red lattice enclosure with hazard-striped rails around a small ribbed tank | Achteckige rote Gitterumzäunung mit Warnstreifen um einen kleinen gerippten Tank | cage kaefig red rot tank hazard warnstreifen
0617 | residential | Double apartment block with green window grid | Doppelter Wohnblock mit grünem Fensterraster | Two tall wings with pale green window grids framed by dark pillars | Zwei hohe Flügel mit hellgrünem Fensterraster zwischen dunklen Pfeilern | green gruen double doppel
0620 | office_block | Curved block with lit window bands | Geschwungener Block mit Leuchtfensterbändern | Half-round block with sloping walls full of lit window bands | Halbrunder Block mit schrägen Wänden voller heller Fensterbänder | curved geschwungen round rund
0623 0671 | asian_house | | | | |
0624 0826 | tank | White silo | Weißes Silo | Tall hexagonal white silo with a pointed top | Hohes sechseckiges weißes Silo mit spitzem Dach | silo white weiss hexagon sechseck
0626 | tank | Triple white silos | Dreifaches weißes Silo | Three hexagonal white silos grouped together | Drei sechseckige weiße Silos nebeneinander | silo white weiss three drei
0627 | tower | Octagonal watchtower | Achteckiger Wachturm | Octagonal lookout room with lights on top of a ribbed pillar | Achteckiger Aussichtsraum mit Lichtern auf einem gerippten Pfeiler | watchtower wachturm lookout aussicht control kontrollturm
0629 | ramp | Sloped brick ramp | Schräge Ziegelrampe | Long sloping surface of red brick with thin rails | Lange schräge Fläche aus rotem Ziegel mit dünnen Geländern | brick ziegel red rot roof dach
0630 | office_block | Office block with yellow window bands | Bürogebäude mit gelben Fensterbändern | Block with continuous yellow window bands and a pale flat roof | Block mit durchgehenden gelben Fensterbändern und hellem Flachdach | yellow gelb
0637 0651 0652 | building | Block with glass pyramid wings | Block mit Glaspyramiden-Flügeln | Central block with a hazard-striped top flanked by glass pyramids | Mittelblock mit gelb-schwarzer Oberseite zwischen Glaspyramiden | glass glas pyramid pyramide hazard warnstreifen
0657 0673 | office_block | Block with sloped window bands | Block mit schrägen Fensterbändern | Block whose sloping walls are covered in bands of lit windows | Block mit schrägen Wänden voller heller Fensterbänder | sloped schraeg
0660 | ramp | White sloped wedge | Weißer schräger Keil | White block with one steep sloped face | Weißer Block mit einer steilen schrägen Seite | wedge keil white weiss
0661 | bunker | Low pitched-roof bunker | Flacher Bunker mit Satteldach | Low grey bunker with a shallow pitched roof | Flacher grauer Bunker mit flachem Satteldach | pitched satteldach
0664 | building | Green hall with hipped roof | Grüne Halle mit Walmdach | Large green hall with a hipped roof and panelled walls | Große grüne Halle mit Walmdach und verkleideten Wänden | green gruen hipped walmdach
0665 | wall | Pair of ribbed steel walls | Zwei gerippte Stahlwände | Two parallel slanted walls of ribbed steel | Zwei parallele schräge Wände aus geripptem Stahl | ribbed gerippt steel stahl
1037 | ramp | Ramp with ribbed railings | Rampe mit gerippten Seitenwänden | Sloping walkway with ribbed steel side rails | Ansteigender Steg mit gerippten Stahlseitenwänden | footbridge steg slope schraege
0666 | building | Truncated pyramid block with red light band | Pyramidenstumpf mit rotem Lichtband | Dark block with sloping walls and a red light band around the flat top | Dunkler Block mit schrägen Wänden und rotem Lichtband um die flache Oberseite | pyramid pyramide red rot
0667 | chimney | Cooling tower | Kühlturm | Tall dark octagonal tower flaring out towards the bottom, like a cooling tower | Hoher dunkler achteckiger Turm, der sich nach unten weitet, wie ein Kühlturm | cooling tower kuehlturm power plant kraftwerk dark dunkel
0668 | office_tower | Cross-shaped tower with lit windows | Kreuzförmiger Turm mit Leuchtfenstern | Stepped cross-shaped tower complex covered in lit window bands | Gestufter kreuzförmiger Turmkomplex voller heller Fensterbänder | cross kreuz stepped gestuft
0669 | building | Dark two-tier block | Dunkler zweistufiger Block | Dark metal block on a slightly wider base | Dunkler Metallblock auf etwas breiterem Sockel | dark dunkel
0670 | building | Dark block on stilts | Dunkler Block auf Stelzen | Dark block raised on legs with a hazard-striped roof edge | Dunkler Block auf Beinen mit gelb-schwarzer Dachkante | stilts stelzen hazard warnstreifen
0818 | office_block | Office block with pale window bands | Bürogebäude mit hellen Fensterbändern | Block with continuous pale green-white window bands and a grey flat roof | Block mit durchgehenden hellen grün-weißen Fensterbändern und grauem Flachdach |
0675 | office_tower | Tower with cream window bands on white base | Turm mit cremefarbenen Fensterbändern auf weißem Sockel | Square tower with cream window bands on a white ribbed base | Quadratischer Turm mit cremefarbenen Fensterbändern auf weißem geripptem Sockel | cream creme white weiss
0676 0904 0703 | building | Grey block on stilts | Grauer Block auf Stelzen | Grey block with panelled walls raised on short legs | Grauer Block mit verkleideten Wänden auf kurzen Beinen | stilts stelzen legs beine
0677 0678 0684 | statue | Zig-zag stone sculpture | Zickzack-Steinskulptur | Twisting zig-zag sculpture of dark marbled stone | Gewundene Zickzack-Skulptur aus dunklem, marmoriertem Stein | sculpture skulptur zigzag zickzack stone stein abstract abstrakt
0679 | statue | Statue: figure holding a red ball, with rays | Statue: Figur hält rote Kugel, mit Strahlen | Thin stick figure holding a red ball above its head, spiky rays fan out behind it | Dünne Strichfigur hält eine rote Kugel über dem Kopf, dahinter fächern spitze Strahlen auf | man person figure holds holding raises ball sphere globe orb red mann mensch figur haelt halten kugel ball globus rot strahlen sonne
0682 | industrial | Hall with sloped roof and emblem | Halle mit Schrägdach und Emblem | Grey hall with steep sloped sides, a round emblem and hazard stripes along the top | Graue Halle mit steilen Schrägseiten, rundem Emblem und Warnstreifen oben | emblem logo sloped schraeg hazard warnstreifen
0683 0970 | chimney | Chimney stack | Schornstein | Tall slim chimney with a flared foot | Hoher schlanker Schornstein mit verbreitertem Fuß | chimney schornstein stack schlot
0686 | temple | | | | |
0687 | bunker | Low pitched-roof bunker | Flacher Bunker mit Satteldach | Low dark bunker with a shallow pitched roof and an entrance | Flacher dunkler Bunker mit flachem Satteldach und Eingang | pitched satteldach
0688 | police | | | Blue building with large POLICE lettering and a glowing white roof edge | Blaues Gebäude mit großem POLICE-Schriftzug und leuchtend weißer Dachkante |
0690 | building | Dark block with arched windows | Dunkler Block mit Bogenfenstern | Dark grey block with rows of tall arched window recesses | Dunkelgrauer Block mit Reihen hoher bogenförmiger Fensternischen | arched bogen windows fenster
0691 | building | White twin block | Weißer Doppelblock | Two low white blocks side by side with glowing roof edges | Zwei flache weiße Blöcke nebeneinander mit leuchtenden Dachkanten | white weiss twin doppel
0692 0785 | industrial | Blue riveted hall | Blaue genietete Halle | Blue riveted hall with steep sloped sides | Blaue genietete Halle mit steilen Schrägseiten | blue blau riveted genietet
0694 | office_block | Cross-shaped block with sloped window bands | Kreuzförmiger Block mit schrägen Fensterbändern | Large cross-shaped low block whose sloping walls are full of lit window bands | Großer kreuzförmiger flacher Block, dessen schräge Wände voller heller Fensterbänder sind | cross kreuz sloped schraeg
0697 | tech_building | Block with window bands and light strips | Block mit Fensterbändern und Lichtleisten | Grey block with horizontal window bands and tall white light strips on one side | Grauer Block mit waagerechten Fensterbändern und hohen weißen Lichtleisten an einer Seite | light strips lichtleisten
0699 | building | Stone hall with front stairs | Steinhalle mit Freitreppe | Dark stone hall with wide stairs leading up to its entrances | Dunkle Steinhalle mit breiten Treppen zu den Eingängen | stone stein stairs treppe marble marmor
0700 | neon_sign | Ramen neon sign between pillars | Ramen-Leuchtreklame zwischen Pfeilern | Board with Japanese neon text (ramen advert) between two stone pillars | Tafel mit japanischer Leuchtschrift (Ramen-Werbung) zwischen zwei Steinpfeilern | ramen japanese japanisch nudeln noodles food essen
0701 0722 0724 | tower | Tapered tower with spikes | Spitz zulaufender Turm mit Stacheln | Grey tower narrowing towards the top, crowned with dark antenna spikes | Grauer, nach oben schmaler werdender Turm, oben mit dunklen Antennenstacheln | antenna antenne spikes stacheln tapered
0704 | office_tower | Dark tower on four feet | Dunkler Turm auf vier Füßen | Tall dark octagonal tower with vertical window strips on four splayed feet | Hoher dunkler achteckiger Turm mit senkrechten Fensterstreifen auf vier gespreizten Füßen | dark dunkel octagonal achteckig feet fuesse
0707 | office_block | Block with sloped window bands | Block mit schrägen Fensterbändern | Block whose sloping walls are covered in bands of lit windows | Block mit schrägen Wänden voller heller Fensterbänder | sloped schraeg
0708 | tech_building | Grey corner building | Graues Eckgebäude | Grey two-part building with a cut corner and a small light on top | Graues zweiteiliges Gebäude mit abgeschrägter Ecke und kleinem Licht oben |
0709 | tower | Octagonal watchtower | Achteckiger Wachturm | Octagonal lookout room with lights on top of a ribbed pillar | Achteckiger Aussichtsraum mit Lichtern auf einem gerippten Pfeiler | watchtower wachturm lookout aussicht control kontrollturm
0710 0727 | building | Long low building | Langes flaches Gebäude | Long low building with small windows and a white-lit roof edge | Langes flaches Gebäude mit kleinen Fenstern und weiß leuchtender Dachkante | barracks baracke long lang
0723 | tech_building | Block with light strips and pharmacy sign | Block mit Lichtleisten und Apothekenschild | Grey block on a brick base with white light strips and a vertical neon sign with a green cross | Grauer Block auf Ziegelsockel mit weißen Lichtleisten und senkrechtem Leuchtschild mit grünem Kreuz | pharmacy apotheke green cross gruenes kreuz neon brick ziegel
0726 | office_block | Block with slanted window roof | Block mit schrägem Fensterdach | Block whose upper part slopes back, covered in lit window bands | Block, dessen oberer Teil schräg zurückspringt, voller heller Fensterbänder | sloped schraeg windows fenster
0728 1437 | building | White hall with window band | Weiße Halle mit Fensterband | White hall with a continuous window band and a glowing roof edge | Weiße Halle mit durchgehendem Fensterband und leuchtender Dachkante | white weiss windows fenster
0729 | industrial | Twin machine block | Doppelter Maschinenblock | Two machine blocks with ribbed pyramid tops, lattice frames and hazard-striped corners | Zwei Maschinenblöcke mit gerippten Pyramidenaufsätzen, Gitterrahmen und gelb-schwarzen Ecken | machine maschine pyramid pyramide hazard warnstreifen twin doppel
0731 0767 | industrial | Dark riveted hall | Dunkle genietete Halle | Dark riveted metal hall with steep sloped sides | Dunkle genietete Metallhalle mit steilen Schrägseiten | dark dunkel riveted genietet
0732 | stadium | Square stadium with lit stands | Quadratisches Stadion mit beleuchteten Rängen | Square stadium ring with lit tiers of seats on a red base | Quadratischer Stadionring mit beleuchteten Sitzrängen auf rotem Sockel | red rot square quadratisch
0733 | temple | L-shaped temple hall | L-förmige Tempelhalle | Long L-shaped hall with a tiled roof and upswept ridge ends | Lange L-förmige Halle mit Ziegeldach und hochgezogenen Firstenden | l-shaped l-foermig
0735 | building | Dark two-tier block | Dunkler zweistufiger Block | Dark metal block on a slightly wider base | Dunkler Metallblock auf etwas breiterem Sockel | dark dunkel
0736 | wall | Red-striped barrier | Rot gestreifte Absperrung | Low barrier panel with red diagonal stripes between two posts | Niedrige Absperrtafel mit roten Schrägstreifen zwischen zwei Pfosten | barrier absperrung red rot stripes streifen roadblock strassensperre
0737 | tech_building | Building with BULLFROG sign | Gebäude mit BULLFROG-Schild | Grey building with large white BULLFROG lettering on the side | Graues Gebäude mit großer weißer BULLFROG-Schrift an der Seite | bullfrog logo lettering schriftzug
0740 0742 | wall | White slanted block | Weißer schräger Block | Small white concrete block with a slanted top | Kleiner weißer Betonblock mit schräger Oberseite | white weiss block
0743 0744 | prop | White concrete bench | Weiße Betonbank | Low white block with an overhanging top, like a bench or plinth | Niedriger weißer Block mit überstehender Platte, wie eine Bank oder ein Sockel | bench bank plinth sockel white weiss seat sitz
0745 | debris | Broken white slab | Zerbrochene weiße Platte | Tilted white slab next to broken fragments | Schräg stehende weiße Platte neben zerbrochenen Stücken | broken kaputt white weiss slab platte
0746 | wall | White U-shaped low wall | Weiße U-förmige niedrige Mauer | Low white wall bent into a U shape | Niedrige weiße Mauer in U-Form | white weiss u-shaped u-foermig
0749 | office_block | Block with slanted window roof | Block mit schrägem Fensterdach | Block whose upper part slopes back, covered in lit window bands | Block, dessen oberer Teil schräg zurückspringt, voller heller Fensterbänder | sloped schraeg windows fenster
0750 0762 | warehouse | Low hangar on hazard-striped feet | Flacher Hangar auf Warnstreifen-Füßen | Low flat building with a ribbed roof, standing on feet painted with hazard stripes | Flaches Gebäude mit geripptem Dach auf gelb-schwarz gestreiften Füßen | hazard warnstreifen hangar
0751 | building | Ribbed block on stilts | Gerippter Block auf Stelzen | Grey ribbed block raised on short legs with a red-striped underside | Grauer gerippter Block auf kurzen Beinen mit rot gestreifter Unterseite | stilts stelzen ribbed gerippt
0753 0758 | building | Long low building | Langes flaches Gebäude | Long low building with small windows and a white-lit roof edge | Langes flaches Gebäude mit kleinen Fenstern und weiß leuchtender Dachkante | barracks baracke long lang
0754 0764 | bunker | Low bunker with lit entrance | Flacher Bunker mit beleuchtetem Eingang | Low bunker with sloped sides and a lit entrance | Flacher Bunker mit schrägen Seiten und beleuchtetem Eingang | entrance eingang
0755 | building | Dark metal tower block | Dunkler Metall-Turmblock | Tall dark metal block with panelled doors | Hoher dunkler Metallblock mit verkleideten Türen | dark dunkel cabinet schrank
0756 | boat | Small cargo boat | Kleines Frachtschiff | Grey boat with a deckhouse, a few crates and a small crane | Graues Schiff mit Deckshaus, ein paar Kisten und kleinem Kran | crane kran
0757 | boat | Container barge | Containerkahn | Long barge loaded with rows of containers and a deckhouse at the stern | Langer Kahn mit Reihen von Containern und Deckshaus am Heck | containers container barge kahn
0759 0760 | pipe | Bent ventilation pipe | Gebogenes Lüftungsrohr | Square duct rising from the ground and bending sideways at the top | Eckiges Rohr, das aus dem Boden kommt und oben zur Seite abknickt | vent lueftung duct kanal bent gebogen
0763 0779 | tower | Tapered tower with spikes | Spitz zulaufender Turm mit Stacheln | Tower narrowing towards the top, crowned with dark antenna spikes | Nach oben schmaler werdender Turm, oben mit dunklen Antennenstacheln | antenna antenne spikes stacheln tapered
0773 0775 | pylon | Tapered pillar with lit cap | Verjüngter Pfeiler mit Leuchtkappe | Tapered concrete pillar with a glowing band under its cap | Nach oben schmaler werdender Betonpfeiler mit Leuchtband unter der Kappe | watchtower wachturm pillar pfeiler light licht
0778 | tech_building | Building with pharmacy neon sign | Gebäude mit Apotheken-Leuchtschild | Grey building with a vertical neon sign showing a green cross and kanji (pharmacy) | Graues Gebäude mit senkrechtem Leuchtschild mit grünem Kreuz und Kanji (Apotheke) | pharmacy apotheke green cross gruenes kreuz kanji neon
0781 | shop | Gun shop with neon sign | Waffenladen mit Leuchtschild | Grey building with a hazard-striped tower corner and a small GUNS neon sign | Graues Gebäude mit gelb-schwarzer Turmecke und kleinem GUNS-Leuchtschild | guns weapons waffen gun shop waffenladen neon hazard warnstreifen
0782 1203 | building | Stepped white block with window strips | Gestufter weißer Block mit Fensterstreifen | Long white block stepping up in tiers, with dark window strips | Langer weißer Block in Stufen, mit dunklen Fensterstreifen | white weiss stepped gestuft
0783 | building | Grey block on stilts | Grauer Block auf Stelzen | Grey block with panelled walls and an emblem, raised on short legs | Grauer Block mit verkleideten Wänden und Emblem auf kurzen Beinen | stilts stelzen legs beine emblem
0787 | building | Dark block with arched windows and white roof edge | Dunkler Block mit Bogenfenstern und weißer Dachkante | Dark two-part block with arched window recesses and a glowing white roof edge | Dunkler zweiteiliger Block mit Bogenfensternischen und leuchtend weißer Dachkante | arched bogen white weiss
0792 | office_block | Horseshoe block with lit window bands | Hufeisenblock mit Leuchtfensterbändern | Horseshoe-shaped block whose sloping walls are covered in lit window bands | Hufeisenförmiger Block mit schrägen Wänden voller heller Fensterbänder | horseshoe hufeisen curved geschwungen
0794 | building | Blue hall with white roof edge | Blaue Halle mit weißer Dachkante | Blue riveted block with a glowing white roof edge | Blauer genieteter Block mit leuchtend weißer Dachkante | blue blau white weiss
0894 | shop | Shop with blue neon front | Laden mit blauer Leuchtfront | Blue riveted block with a glowing white roof edge and a blue neon sign | Blauer genieteter Block mit leuchtend weißer Dachkante und blauem Leuchtschild | neon blue blau sign schild
0800 0817 | building | Dark hall with entrance steps | Dunkle Halle mit Eingangsstufen | Dark panelled hall with a sloped roof edge and steps up to the entrance | Dunkle verkleidete Halle mit schräger Dachkante und Stufen zum Eingang | dark dunkel steps stufen entrance eingang
0801 0813 | warehouse | Low hangar on hazard-striped feet | Flacher Hangar auf Warnstreifen-Füßen | Low flat building with a ribbed roof, standing on feet painted with hazard stripes | Flaches Gebäude mit geripptem Dach auf gelb-schwarz gestreiften Füßen | hazard warnstreifen hangar
0802 | building | Brown stacked block on splayed base | Brauner Stapelblock auf gespreiztem Sockel | Three stacked brown blocks with window slits on a grey splayed base | Drei gestapelte braune Blöcke mit Fensterschlitzen auf grauem, gespreiztem Sockel | brown braun stacked gestapelt
0803 | pylon | T-shaped support pillar | T-förmiger Stützpfeiler | Dark pillar with an angled side wing and a steel lattice head | Dunkler Pfeiler mit schrägem Seitenflügel und Stahlgitterkopf | support stuetze lattice gitter
0804 | tech_building | Dark panelled block | Dunkler verkleideter Block | Dark grey block with technical panelling | Dunkelgrauer Block mit technischer Verkleidung | dark dunkel
0805 | tech_building | | | | |
0811 | neon_sign | GOKURAKU and anime neon signs | GOKURAKU- und Anime-Leuchtschilder | Green GOKURAKU and red Japanese neon lettering mounted on a bar | Grüne GOKURAKU- und rote japanische Leuchtschrift auf einem Träger | gokuraku anime green gruen red rot japanese japanisch
0816 | stairs | Zig-zag stairs | Zickzack-Treppe | Dark stairs zig-zagging between small landings | Dunkle Treppe im Zickzack zwischen kleinen Absätzen | zigzag zickzack
0823 | tower | Twin hexagonal towers with hazard stripes | Hexagonale Zwillingstürme mit Warnstreifen | Two towers of stacked hexagonal drums with yellow-black hazard bands | Zwei Türme aus gestapelten sechseckigen Trommeln mit gelb-schwarzen Warnbändern | hexagon sechseck twin zwillings hazard warnstreifen
0824 | office_block | Block with lit window grid and sloped wings | Block mit Leuchtfensterraster und schrägen Flügeln | Tall block with a lit window grid flanked by lower wings with sloping window walls | Hoher Block mit hellem Fensterraster zwischen niedrigeren Flügeln mit schrägen Fensterwänden |
0825 | bunker | Low bunker with lit entrance | Flacher Bunker mit beleuchtetem Eingang | Low bunker with sloped sides and a lit entrance | Flacher Bunker mit schrägen Seiten und beleuchtetem Eingang | entrance eingang
0827 | building | Cluster of hexagonal blocks | Gruppe sechseckiger Blöcke | Several dark hexagonal blocks grouped together | Mehrere dunkle sechseckige Blöcke als Gruppe | hexagon sechseck cluster gruppe
0828 | tech_building | Twin dark tech blocks | Dunkle Doppel-Technikblöcke | Two tall dark panelled blocks side by side with a small dish | Zwei hohe dunkle verkleidete Blöcke nebeneinander mit kleiner Schüssel | dark dunkel twin doppel dish schuessel
0829 | building | Long dark building | Langes dunkles Gebäude | Long low dark building with a few small windows | Langes niedriges dunkles Gebäude mit wenigen kleinen Fenstern | long lang dark dunkel
0830 | building | Dark two-tier block with sign | Dunkler zweistufiger Block mit Schild | Dark metal block on a wider base with a small sign | Dunkler Metallblock auf breiterem Sockel mit kleinem Schild | dark dunkel
0834 | building | Dark two-tier block with blue neon sign | Dunkler zweistufiger Block mit blauem Leuchtschild | Dark metal block on a wider base with a vertical blue neon sign | Dunkler Metallblock auf breiterem Sockel mit senkrechtem blauem Leuchtschild | dark dunkel neon blue blau
0831 | vent | Angled vent housing | Abgewinkeltes Lüftungsgehäuse | Angled metal duct housing with vents and yellow hazard stripes | Abgewinkeltes Metallgehäuse mit Lüftungsgittern und gelben Warnstreifen | duct kanal hazard warnstreifen
0832 | landing_pad | Hexagonal landing platform | Sechseckige Landeplattform | Low hexagonal platform of stacked plates with a yellow edge | Niedrige sechseckige Plattform aus gestapelten Platten mit gelbem Rand | hexagon sechseck yellow gelb
0835 | office_block | Oval block with lit window bands | Ovaler Block mit Leuchtfensterbändern | Oval block whose sloping walls are covered in lit window bands | Ovaler Block mit schrägen Wänden voller heller Fensterbänder | oval round rund
0840 | ramp | Low ramp with hazard stripes | Flache Rampe mit Warnstreifen | Short low ramp painted with yellow-black hazard stripes | Kurze flache Rampe mit gelb-schwarzen Warnstreifen | hazard warnstreifen
0842 | building | Long low white building | Langes flaches weißes Gebäude | Long low white building with small windows and a lit roof edge | Langes flaches weißes Gebäude mit kleinen Fenstern und heller Dachkante | white weiss long lang
0844 | fence | Red lattice cage with post | Roter Gitterkäfig mit Pfosten | Octagonal red lattice enclosure around a tall post | Achteckige rote Gitterumzäunung um einen hohen Pfosten | cage kaefig red rot post pfosten
0845 | tower | White tapered tower with spikes | Weißer spitz zulaufender Turm mit Stacheln | White tower narrowing towards the top, crowned with dark antenna spikes | Weißer, nach oben schmaler werdender Turm, oben mit dunklen Antennenstacheln | white weiss antenna antenne spikes stacheln tapered
0846 | building | Long low building with glass front | Langer Flachbau mit Glasfront | Long low white building with glazed ends | Langer flacher weißer Bau mit verglasten Enden | glass glas white weiss
0847 | office_block | Twin blocks with lit window grids | Doppelblock mit Leuchtfensterraster | Two tall blocks with lit window grids joined by a lower sloped section | Zwei hohe Blöcke mit hellem Fensterraster, verbunden durch einen niedrigeren schrägen Teil | twin doppel
0851 | wall | Sloped concrete wall | Schräge Betonmauer | Thick concrete wall segment with one sloped face | Dickes Betonmauerstück mit einer schrägen Seite | concrete beton barrier sperre
0853 | pylon | Spiked mast with yellow crossbar | Stachelmast mit gelbem Querbalken | Tall angular mast with spiky arms and a small yellow crossbar | Hoher kantiger Mast mit stacheligen Armen und kleinem gelbem Querbalken | spike stachel sculpture skulptur
0856 1352 1364 | pylon | Pair of steel lattice posts | Paar Stahlgitterpfosten | Two separate short steel lattice posts | Zwei einzelne kurze Stahlgitterpfosten | lattice gitter posts pfosten pair paar
0857 0991 | industrial | Machine block with pyramid top | Maschinenblock mit Pyramidenaufsatz | Block with a ribbed pyramid top, lattice frames and hazard-striped corners | Block mit geripptem Pyramidenaufsatz, Gitterrahmen und gelb-schwarzen Ecken | machine maschine pyramid pyramide hazard warnstreifen
0858 | office_block | Office block with yellow window bands | Bürogebäude mit gelben Fensterbändern | Block with continuous yellow window bands and a grey flat roof | Block mit durchgehenden gelben Fensterbändern und grauem Flachdach | yellow gelb
0859 0860 | antenna | Lattice mast with dish | Gittermast mit Schüssel | Steel lattice mast with a large tilted dish panel near the top | Stahlgittermast mit großer schräger Schüssel nahe der Spitze | dish schuessel satellite satellit radar
0863 0866 0867 0933 0934 | prop | Concrete bench | Betonbank | Long grey concrete bench with a backrest | Lange graue Betonbank mit Rückenlehne | bench bank seat sitz concrete beton
0864 | stairs | Steep stairway | Steile Treppe | Steep flight of steps with thin railings | Steile Treppe mit dünnen Geländern | railing gelaender steep steil
0865 | building | Dark stone hall | Dunkle Steinhalle | Large block clad in dark marbled stone | Großer Block mit dunklem, marmoriertem Stein verkleidet | stone stein marble marmor
0869 | gate | Grille gate between posts | Gittertor zwischen Pfosten | Barred grille between two posts, anchored with cables to round weights | Gitter zwischen zwei Pfosten, mit Seilen an runden Gewichten verankert | grille gitter bars stangen portcullis fallgitter cables seile
0870 | wall | Small L-shaped concrete block | Kleiner L-förmiger Betonblock | Small concrete block with a sloped overhang | Kleiner Betonblock mit schrägem Überstand | l-shaped l-foermig
0871 | sign_board | Light grey signboard on stand | Hellgraue Tafel auf Gestell | Slanted light grey board on steel lattice legs | Schräge hellgraue Tafel auf Stahlgitterbeinen |
0892 | sign_board | Dark signboard on stand | Dunkle Tafel auf Gestell | Slanted dark board with rivets on steel lattice legs | Schräge dunkle Tafel mit Nieten auf Stahlgitterbeinen | dark dunkel
0872 | rotunda | Octagonal building with light band | Achteckiger Bau mit Lichtband | Low octagonal grey building with a glowing band under the roof | Niedriger achteckiger grauer Bau mit leuchtendem Band unter dem Dach | octagonal achteckig light licht
0873 | tech_building | Building with BULLFROG sign | Gebäude mit BULLFROG-Schild | Grey building with large white BULLFROG lettering on the side | Graues Gebäude mit großer weißer BULLFROG-Schrift an der Seite | bullfrog logo lettering schriftzug
0874 | office_block | Sloped block with lit window bands | Schräger Block mit Leuchtfensterbändern | Block whose sloping walls are covered in bands of lit green-white windows | Block mit schrägen Wänden voller heller grün-weißer Fensterbänder | sloped schraeg
0875 | house | Small grey house | Kleines graues Haus | Two-storey grey house with windows and a door | Zweistöckiges graues Haus mit Fenstern und Tür | windows fenster door tuer
0876 | building | Dark block on stilts | Dunkler Block auf Stelzen | Dark block raised on legs with a hazard-striped roof edge | Dunkler Block auf Beinen mit gelb-schwarzer Dachkante | stilts stelzen hazard warnstreifen
0879 | tech_building | Block with white light strips on brick base | Block mit weißen Lichtleisten auf Ziegelsockel | Grey block with tall white light strips, red brick ground floor | Grauer Block mit hohen weißen Lichtleisten, Erdgeschoss aus rotem Ziegel | brick ziegel light strips lichtleisten
0882 0898 | building | Dark block with white roof edge | Dunkler Block mit weißer Dachkante | Dark panelled block with arched windows and a glowing white roof edge | Dunkler verkleideter Block mit Bogenfenstern und leuchtend weißer Dachkante | dark dunkel white weiss arched bogen
0883 | bunker | Low bunker with lit entrance | Flacher Bunker mit beleuchtetem Eingang | Low bunker with sloped sides and a lit entrance | Flacher Bunker mit schrägen Seiten und beleuchtetem Eingang | entrance eingang
0884 0885 0886 0887 0888 | wall | Concrete barrier block | Betonsperrblock | Angular grey concrete block, like a road barrier | Kantiger grauer Betonblock, wie eine Straßensperre | barrier sperre roadblock strassensperre block
0890 | tech_building | Grey block with light bands | Grauer Block mit Lichtbändern | Grey block with two glowing white bands around it and graffiti | Grauer Block mit zwei leuchtenden weißen Bändern und Graffiti | light licht graffiti
0891 | building | Grey hall | Graue Halle | Low grey hall with panelled walls | Niedrige graue Halle mit verkleideten Wänden | hall halle
0895 | statue | Statue: spiky white figure | Statue: stachelige weiße Figur | Thin white figure with spiky rays fanning out above it | Dünne weiße Figur, über der spitze Strahlen auffächern | man person figure mann figur spikes stacheln white weiss
0896 | building | Grey block on stilts | Grauer Block auf Stelzen | Grey block with panelled walls and an emblem, raised on short legs | Grauer Block mit verkleideten Wänden und Emblem auf kurzen Beinen | stilts stelzen legs beine emblem
0897 | prop | Scattered small red markers | Verstreute kleine rote Markierungen | A few tiny red parts spread over a very wide area (136 m) | Ein paar winzige rote Teile, über eine sehr große Fläche (136 m) verteilt | markers markierungen red rot
0899 | building | Long low building | Langes flaches Gebäude | Long low building with small windows and a white-lit roof edge | Langes flaches Gebäude mit kleinen Fenstern und weiß leuchtender Dachkante | barracks baracke long lang
0900 | tech_building | Blue block with side light strips | Blauer Block mit seitlichen Lichtleisten | Blue-grey block with vertical light strips on one side | Blaugrauer Block mit senkrechten Lichtleisten an einer Seite | blue blau light strips lichtleisten
0902 | pylon | Dark square column | Dunkle quadratische Säule | Tall dark square column | Hohe dunkle quadratische Säule | column saeule dark dunkel
0903 | neon_sign | BULLFROG sign on lattice beam | BULLFROG-Schild auf Gitterträger | White BULLFROG lettering on a board mounted along a steel lattice beam | Weiße BULLFROG-Schrift auf einer Tafel an einem Stahlgitterträger | bullfrog logo lattice gitter
0905 | tech_building | Building with BULLFROG sign | Gebäude mit BULLFROG-Schild | Grey building with large white BULLFROG lettering on the side | Graues Gebäude mit großer weißer BULLFROG-Schrift an der Seite | bullfrog logo lettering schriftzug
0906 | neon_sign | Ramen neon sign between pillars | Ramen-Leuchtreklame zwischen Pfeilern | Board with Japanese neon text (ramen advert) between two stone pillars | Tafel mit japanischer Leuchtschrift (Ramen-Werbung) zwischen zwei Steinpfeilern | ramen japanese japanisch nudeln noodles food essen
0908 | road_bridge | | | | |
0910 | office_block | Office block with pale window bands | Bürogebäude mit hellen Fensterbändern | Block with continuous pale green-white window bands and a grey flat roof | Block mit durchgehenden hellen grün-weißen Fensterbändern und grauem Flachdach |
0911 | tower | Red octagonal watchtower | Roter achteckiger Wachturm | Octagonal lookout room with red walls and lights on a ribbed pillar | Achteckiger Aussichtsraum mit roten Wänden und Lichtern auf geripptem Pfeiler | watchtower wachturm red rot octagonal achteckig
0912 1186 1187 1189 | pylon | T-shaped support pillar | T-förmiger Stützpfeiler | Pillar with two angled side wings and a steel lattice head | Pfeiler mit zwei schrägen Seitenflügeln und Stahlgitterkopf | support stuetze lattice gitter
0914 | wall | Very long white wall | Sehr lange weiße Mauer | White wall about 80 m long with a row of small lights | Etwa 80 m lange weiße Mauer mit einer Reihe kleiner Lichter | white weiss long lang
0924 | bunker | Low bunker with hazard stripes | Flacher Bunker mit Warnstreifen | Low bunker with sloped sides, a lit entrance and yellow-black hazard stripes on the corners | Flacher Bunker mit schrägen Seiten, beleuchtetem Eingang und gelb-schwarzen Warnstreifen an den Ecken | hazard warnstreifen entrance eingang
0925 0926 | wall | Curved barrier with small canopy | Gebogene Absperrung mit kleinem Dach | Curved ribbed barrier wall around a small umbrella-shaped canopy | Gebogene gerippte Absperrwand um ein kleines schirmförmiges Dach | curved gebogen canopy dach kiosk
0936 | statue | Statue: figure holding a red ball, with rays | Statue: Figur hält rote Kugel, mit Strahlen | Thin stick figure holding a red ball above its head, spiky rays fan out behind it | Dünne Strichfigur hält eine rote Kugel über dem Kopf, dahinter fächern spitze Strahlen auf | man person figure holds holding raises ball sphere globe orb red mann mensch figur haelt halten kugel ball globus rot strahlen sonne
0937 | building | Stone hall with front stairs | Steinhalle mit Freitreppe | Dark stone hall with steps leading up to its entrances | Dunkle Steinhalle mit Treppen zu den Eingängen | stone stein stairs treppe marble marmor
0938 | building | Long low white building | Langes flaches weißes Gebäude | Long low white building with small windows and a lit roof edge | Langes flaches weißes Gebäude mit kleinen Fenstern und heller Dachkante | white weiss long lang
0941 | statue | Statue: two figures holding red balls | Statue: zwei Figuren halten rote Kugeln | Two thin figures side by side, each holding a red ball above its head | Zwei dünne Figuren nebeneinander, jede hält eine rote Kugel über den Kopf | men people figures two holding balls spheres red maenner menschen figuren zwei halten kugeln rot paar pair
0942 1132 1166 | fence | White picket fence piece | Weißes Lattenzaunstück | Short piece of tall white picket fence | Kurzes Stück eines hohen weißen Lattenzauns | picket white wood latten lattenzaun weiss holz gartenzaun
0943 0944 0952 0953 0954 0955 | fence | Low white picket fence | Niedriger weißer Lattenzaun | Low white picket fence with pointed slats | Niedriger weißer Lattenzaun mit spitzen Latten | picket white wood latten lattenzaun weiss holz gartenzaun low niedrig
0945 | fence_broken | Broken white picket fence | Kaputter weißer Lattenzaun | White picket fence with a broken gap in the middle | Weißer Lattenzaun mit herausgebrochener Lücke in der Mitte | picket white latten weiss
0947 0950 0961 1153 1270 1272 | fence | White picket fence | Weißer Lattenzaun | Straight section of tall white picket fence with stepped pointed tops | Gerades Stück eines hohen weißen Lattenzauns mit gestuften spitzen Latten | picket white wood latten lattenzaun weiss holz gartenzaun
1273 | fence_corner | White picket fence corner | Weiße Lattenzaun-Ecke | Bent section of tall white picket fence | Abgewinkeltes Stück eines hohen weißen Lattenzauns | picket white wood latten lattenzaun weiss holz gartenzaun
1283 | fence | White picket fence | Weißer Lattenzaun | Straight section of tall white picket fence with stepped pointed tops | Gerades Stück eines hohen weißen Lattenzauns mit gestuften spitzen Latten | picket white wood latten lattenzaun weiss holz gartenzaun
0946 1328 | fence_corner | | | | |
1303 | fence | | | | |
0948 0957 0959 0958 | building | Long low building | Langes flaches Gebäude | Long low building with small windows and a white-lit roof edge | Langes flaches Gebäude mit kleinen Fenstern und weiß leuchtender Dachkante | barracks baracke long lang
0949 | police | Police bunker with badge | Polizeibunker mit Abzeichen | Low blue bunker with POLICE lettering, yellow edges and a police badge over the entrance | Flacher blauer Bunker mit POLICE-Schriftzug, gelben Kanten und Polizeiabzeichen über dem Eingang | badge abzeichen bunker yellow gelb
0968 0977 | tech_building | Building with BULLFROG sign | Gebäude mit BULLFROG-Schild | Grey building with large white BULLFROG lettering on the side | Graues Gebäude mit großer weißer BULLFROG-Schrift an der Seite | bullfrog logo lettering schriftzug
0969 | industrial | Green octagonal building with hazard stripes | Grüner achteckiger Bau mit Warnstreifen | Green octagonal building with sloping hazard-striped roof wings | Grüner achteckiger Bau mit schrägen, gelb-schwarz gestreiften Dachflügeln | green gruen octagonal achteckig hazard warnstreifen
0972 | vent | Angled vent housing | Abgewinkeltes Lüftungsgehäuse | Angled metal duct housing with vents and yellow hazard stripes | Abgewinkeltes Metallgehäuse mit Lüftungsgittern und gelben Warnstreifen | duct kanal hazard warnstreifen
0973 | road_bridge | | | | |
0974 0975 | industrial | Row of sloped-roof halls | Reihe von Hallen mit Schrägdach | Several grey halls side by side with steep sloped roofs, emblems and hazard stripes, like a sawtooth factory | Mehrere graue Hallen nebeneinander mit steilen Schrägdächern, Emblemen und Warnstreifen, wie eine Sheddach-Fabrik | factory fabrik sawtooth sheddach row reihe
0978 | shop | Grey corner shop with red awning | Graues Eckgeschäft mit roter Markise | Grey two-part building with a cut corner, a red awning and a small sign | Graues zweiteiliges Gebäude mit abgeschrägter Ecke, roter Markise und kleinem Schild | awning markise red rot
0995 0996 | girders | Steel lattice gantry | Stahlgitter-Portal | Gantry of steel lattice beams on legs, like a crane frame | Portal aus Stahlgitterträgern auf Beinen, wie ein Krangerüst | gantry portal crane kran frame geruest
1005 | pylon | Green tapered pillar with lit cap | Grüner verjüngter Pfeiler mit Leuchtkappe | Tapered green pillar with slit windows and a glowing band under its cap | Nach oben schmaler werdender grüner Pfeiler mit Schlitzfenstern und Leuchtband unter der Kappe | green gruen watchtower wachturm
1010 1011 | road | Long road deck | Langes Fahrbahndeck | Long straight road deck with a yellow centre line and lights, on low supports | Langes gerades Fahrbahndeck mit gelber Mittellinie und Lichtern auf niedrigen Stützen | bridge bruecke lights lichter
1015 | building | Stepped white block with window strips | Gestufter weißer Block mit Fensterstreifen | Long white block stepping up in tiers, with dark window strips | Langer weißer Block in Stufen, mit dunklen Fensterstreifen | white weiss stepped gestuft
1016 | shop | Shop with blue neon front | Laden mit blauer Leuchtfront | Dark block with a glowing white roof edge and a blue neon sign over the entrance | Dunkler Block mit leuchtend weißer Dachkante und blauem Leuchtschild über dem Eingang | neon blue blau sign schild storefront ladenfront
1017 | tech_building | Dark panelled block | Dunkler verkleideter Block | Dark grey block with technical panelling and a small door | Dunkelgrauer Block mit technischer Verkleidung und kleiner Tür | dark dunkel
1018 | tech_building | Dark block with GOKURAKU sign | Dunkler Block mit GOKURAKU-Schild | Dark block with a glowing white roof edge and a green GOKURAKU neon sign | Dunkler Block mit leuchtend weißer Dachkante und grünem GOKURAKU-Leuchtschild | gokuraku green gruen neon
1019 | tech_building | Dark block with pharmacy sign | Dunkler Block mit Apothekenschild | Dark block with a glowing white roof edge and a vertical neon sign with a green cross | Dunkler Block mit leuchtend weißer Dachkante und senkrechtem Leuchtschild mit grünem Kreuz | pharmacy apotheke green cross gruenes kreuz neon
1020 | neon_sign | 100% neon sign panel | 100%-Leuchtschild | Tall black panel with an orange-red face and "100%" lettering | Hohe schwarze Tafel mit orange-rotem Gesicht und "100%"-Schrift | 100 percent prozent orange red rot face gesicht
1021 1022 1023 | container | Wooden crate | Holzkiste | Large wooden crate with cross braces | Große Holzkiste mit Kreuzstreben | wood holz crate kiste box cargo fracht
1024 1025 | container | Stacked wooden crates | Gestapelte Holzkisten | Two wooden crates stacked on top of each other | Zwei aufeinandergestapelte Holzkisten | wood holz crates kisten stacked gestapelt cargo fracht
1026 | platform | Platform on legs | Plattform auf Beinen | Wide flat deck carried by sloping legs, like a table | Breites flaches Deck auf schrägen Beinen, wie ein Tisch | table tisch legs beine deck
1027 | industrial | Small grey hall with hazard stripe | Kleine graue Halle mit Warnstreifen | Small grey hall with a curved side and a hazard stripe along the roof | Kleine graue Halle mit gewölbter Seite und Warnstreifen am Dach | hazard warnstreifen curved gewoelbt
1028 | office_tower | Dark slim tower | Dunkler schmaler Turm | Tall slim dark tower with vertical window strips | Hoher schmaler dunkler Turm mit senkrechten Fensterstreifen | dark dunkel slim schmal
1029 | industrial | Small grey hall with hazard stripe | Kleine graue Halle mit Warnstreifen | Small grey hall with a curved side and a hazard stripe along the roof | Kleine graue Halle mit gewölbter Seite und Warnstreifen am Dach | hazard warnstreifen curved gewoelbt
1030 | building | Dark low hall with arched recesses | Dunkle flache Halle mit Bogennischen | Dark panelled hall with arched wall recesses | Dunkle verkleidete Halle mit bogenförmigen Wandnischen | dark dunkel arched bogen
1031 1033 | house | White hut with curved roof | Weiße Hütte mit gewölbtem Dach | Small white hut with a rounded roof | Kleine weiße Hütte mit gerundetem Dach | hut huette white weiss curved gewoelbt
1032 1038 1040 | walkway | Short walkway piece | Kurzes Stegstück | Short piece of walkway with a railing | Kurzes Stegstück mit Geländer | railing gelaender
1034 | building | Block with white roof edge | Block mit weißer Dachkante | Grey-blue block with a darker lower floor and a glowing white roof edge | Graublauer Block mit dunklerem Erdgeschoss und leuchtend weißer Dachkante | white weiss
1035 1041 1036 1044 1057 1058 | building | White tiled block with outside stairs | Weiß gefliester Block mit Außentreppe | White tiled block with a glowing roof edge and a staircase outside | Weiß gefliester Block mit leuchtender Dachkante und Außentreppe | white weiss tiles fliesen stairs treppe
1064 1065 | building | White tiled block with stripes and stairs | Weiß gefliester Block mit Streifen und Treppe | White tiled block with cream stripes at the top and an outside staircase | Weiß gefliester Block mit cremefarbenen Streifen oben und Außentreppe | white weiss tiles fliesen stairs treppe stripes streifen
1056 | building | White tiled twin block with walkway | Weiß gefliester Doppelblock mit Steg | Two white tiled blocks joined by a walkway along the front | Zwei weiß geflieste Blöcke, verbunden durch einen Steg an der Front | white weiss tiles fliesen twin doppel walkway steg
1043 1086 1088 | ruin | Damaged white tiled wall | Beschädigte weiß geflieste Wand | White tiled wall panel with holes blasted into it | Weiß geflieste Wandplatte mit herausgesprengten Löchern | wall wand white weiss holes loecher tiles fliesen
1066 | wall | White tiled wall panel | Weiß geflieste Wandplatte | Flat white tiled wall panel | Flache, weiß geflieste Wandplatte | white weiss tiles fliesen
1092 | building | Grey block with hipped top | Grauer Block mit Walmdach | Grey block with a patterned hipped top | Grauer Block mit gemustertem Walmdach | hipped walmdach
1052 | temple | Temple complex | Tempelanlage | Group of halls with blue tiled roofs and upswept ridges | Gruppe von Hallen mit blauen Ziegeldächern und hochgezogenen Firsten | complex anlage group gruppe
1053 | building | Dark hall with hipped roof | Dunkle Halle mit Walmdach | Dark panelled hall with a hipped roof | Dunkle verkleidete Halle mit Walmdach | dark dunkel hipped walmdach
1054 | building | Twin dark blocks with stairs | Dunkler Doppelblock mit Treppen | Two dark blocks side by side with outside stairs and a walkway | Zwei dunkle Blöcke nebeneinander mit Außentreppen und Steg | dark dunkel stairs treppe twin doppel
1059 1060 | tech_building | Blue block with light strips and emblem | Blauer Block mit Lichtleisten und Emblem | Blue-grey block with tall white light strips and a round emblem | Blaugrauer Block mit hohen weißen Lichtleisten und rundem Emblem | blue blau light strips lichtleisten emblem
1062 | platform | Low white platform | Flache weiße Plattform | Low white slab with sloped edges | Flache weiße Platte mit schrägen Kanten | white weiss slab platte
1063 | building | Grey stone block | Grauer Steinblock | Block of grey speckled stone with a rounded top edge | Block aus grauem gesprenkeltem Stein mit gerundeter Oberkante | stone stein
1067 1070 1071 | ruin | White tiled block with scorched roof | Weiß gefliester Block mit verbranntem Dach | White tiled block with burn marks on the roof | Weiß gefliester Block mit Brandspuren auf dem Dach | burnt verbrannt scorched white weiss tiles fliesen
1068 1069 | building | White tiled block with white roof edge | Weiß gefliester Block mit weißer Dachkante | White tiled block with a glowing roof edge | Weiß gefliester Block mit leuchtender Dachkante | white weiss tiles fliesen
1072 | building | Dark block with outside stairs | Dunkler Block mit Außentreppe | Dark panelled block with a glowing white roof edge and an outside staircase | Dunkler verkleideter Block mit leuchtend weißer Dachkante und Außentreppe | dark dunkel stairs treppe
1073 1100 | stairs | Outside staircase with landing | Außentreppe mit Podest | Metal staircase rising to a small landing with railings | Metalltreppe, die zu einem kleinen Podest mit Geländer führt | railing gelaender landing podest metal metall
1074 1075 1076 1095 1096 1097 1098 | building | Dark block with outside stairs | Dunkler Block mit Außentreppe | Dark panelled block with a glowing white roof edge and an outside staircase | Dunkler verkleideter Block mit leuchtend weißer Dachkante und Außentreppe | dark dunkel stairs treppe
1077 | building | Cluster of small white blocks | Gruppe kleiner weißer Blöcke | Several small white blocks with lit roof edges grouped together | Mehrere kleine weiße Blöcke mit hellen Dachkanten als Gruppe | cluster gruppe white weiss
1078 1079 | building | Dark low hall with arched recesses | Dunkle flache Halle mit Bogennischen | Dark panelled hall with arched wall recesses | Dunkle verkleidete Halle mit bogenförmigen Wandnischen | dark dunkel arched bogen
1082 | fence_broken | Bent mesh fence | Verbogener Maschendrahtzaun | Wire-mesh fence with one section bent down | Maschendrahtzaun, bei dem ein Feld nach unten gebogen ist | bent verbogen
1083 1084 | debris | Twisted metal strip | Verdrehter Metallstreifen | Long twisted strip of torn metal | Langer verdrehter Streifen aus zerrissenem Metall | twisted verdreht strip streifen torn zerrissen
1085 1104 | building | White block on dark base | Weißer Block auf dunklem Sockel | White upper block with a lit roof edge overhanging a dark ground floor | Weißer Oberbau mit heller Dachkante über einem dunklen Erdgeschoss | white weiss dark dunkel
1087 1089 | ruin | Damaged white tiled wall | Beschädigte weiß geflieste Wand | White tiled wall panel with holes blasted into it | Weiß geflieste Wandplatte mit herausgesprengten Löchern | wall wand white weiss holes loecher tiles fliesen
1090 1091 | building | White tiled block with outside stairs | Weiß gefliester Block mit Außentreppe | White tiled block with a glowing roof edge and a staircase outside | Weiß gefliester Block mit leuchtender Dachkante und Außentreppe | white weiss tiles fliesen stairs treppe
1093 | wall | White wall corner | Weiße Mauerecke | Two white wall panels meeting at a right angle | Zwei weiße Wandplatten im rechten Winkel | white weiss corner ecke
1094 | girders | Wrecked lattice crane | Zerstörter Gitterkran | Collapsed steel lattice crane with a cab and scattered parts | Eingestürzter Stahlgitterkran mit Kabine und verstreuten Teilen | crane kran wrecked zerstoert
1105 | tech_building | Block with red neon sign | Block mit roter Leuchtschrift | Block with a glowing white roof edge and a red Japanese neon sign | Block mit leuchtend weißer Dachkante und roter japanischer Leuchtschrift | neon red rot japanese japanisch anime
1106 | tech_building | Block with GOKURAKU sign | Block mit GOKURAKU-Schild | Block with a glowing white roof edge and a green GOKURAKU neon sign | Block mit leuchtend weißer Dachkante und grünem GOKURAKU-Leuchtschild | gokuraku green gruen neon
1107 | tech_building | Block with pharmacy sign | Block mit Apothekenschild | Block with a glowing white roof edge and a vertical neon sign with a green cross | Block mit leuchtend weißer Dachkante und senkrechtem Leuchtschild mit grünem Kreuz | pharmacy apotheke green cross gruenes kreuz neon
1108 | building | Dark block with white roof edge | Dunkler Block mit weißer Dachkante | Dark panelled block with a glowing white roof edge | Dunkler verkleideter Block mit leuchtend weißer Dachkante | dark dunkel white weiss
1109 | building | Blue-grey block with white roof edge | Blaugrauer Block mit weißer Dachkante | Blue-grey block with dark windows and a glowing white roof edge | Blaugrauer Block mit dunklen Fenstern und leuchtend weißer Dachkante | blue blau white weiss
1110 | building | Dark block with arched windows and white roof edge | Dunkler Block mit Bogenfenstern und weißer Dachkante | Dark block with arched window recesses and a glowing white roof edge | Dunkler Block mit Bogenfensternischen und leuchtend weißer Dachkante | arched bogen white weiss
1111 | tech_building | Grey block with vents and emblem | Grauer Block mit Lüftungen und Emblem | Grey block with rounded edges, large vents and a round emblem | Grauer Block mit gerundeten Kanten, großen Lüftungsgittern und rundem Emblem | vents lueftung emblem
1112 1113 1114 | building | Grey block with tiled roof slab | Grauer Block mit gefliester Dachplatte | Grey block under an overhanging white tiled roof slab | Grauer Block unter überstehender, weiß gefliester Dachplatte | tiles fliesen roof dach graffiti
1115 | asian_house | | | | |
1123 | pylon | Tall thin pillar | Hohe dünne Säule | Tall, thin pillar with a flared foot | Hohe, dünne Säule mit verbreitertem Fuß | pillar saeule column
1124 | building | White octagonal building with sloped wings | Weißer achteckiger Bau mit schrägen Flügeln | White octagonal building with sloping side wings and a light band | Weißer achteckiger Bau mit schrägen Seitenflügeln und Lichtband | white weiss octagonal achteckig
1125 | building | White octagonal building with sloped wings | Weißer achteckiger Bau mit schrägen Flügeln | White octagonal building with sloping side wings and a light band | Weißer achteckiger Bau mit schrägen Seitenflügeln und Lichtband | white weiss octagonal achteckig
1126 | building | Dark block with window band on splayed base | Dunkler Block mit Fensterband auf gespreiztem Sockel | Dark block with a band of windows at the top, standing on a splayed base | Dunkler Block mit Fensterband oben auf gespreiztem Sockel | dark dunkel windows fenster
1128 | asian_house | Dark pagoda-style house | Dunkles Haus im Pagodenstil | Dark house with stacked tiered roofs and a window band | Dunkles Haus mit gestaffelten Dächern und Fensterband | dark dunkel
1129 1130 | building | Pair of grey blocks with white roof edges | Zwei graue Blöcke mit weißen Dachkanten | Two grey blocks placed close together, each with a glowing white roof edge | Zwei nah beieinanderstehende graue Blöcke mit leuchtend weißen Dachkanten | pair paar two zwei
1131 | fence | | | | |
1134 | warehouse | Low hangar with entrance ramps | Flacher Hangar mit Zufahrtsrampen | Low dark building with a ribbed roof and ramps leading to its entrances | Flaches dunkles Gebäude mit geripptem Dach und Rampen zu den Eingängen | ramps rampen hangar
1137 | debris | Broken concrete chunk | Betonbrocken | Large broken piece of grey concrete | Großer zerbrochener Brocken aus grauem Beton | rubble truemmer concrete beton chunk brocken rock fels
1138 1154 1161 1163 | building | Block with cream stripes | Block mit cremefarbenen Streifen | Grey or white tiled block with cream stripes along the top edge | Grauer oder weiß gefliester Block mit cremefarbenen Streifen an der Oberkante | stripes streifen cream creme
1140 | shop | Tall shop with blue neon front | Hoher Laden mit blauer Leuchtfront | Tall dark block with a blue neon sign at street level and a white tiled roof slab | Hoher dunkler Block mit blauem Leuchtschild im Erdgeschoss und weiß gefliester Dachplatte | neon blue blau sign schild
1141 1143 1213 1215 1216 | wall | Low brick wall with white coping | Niedrige Ziegelmauer mit weißer Abdeckung | Low red brick wall with a white top, like a planter or kerb | Niedrige rote Ziegelmauer mit weißer Abdeckung, wie ein Pflanzkübel oder Randstein | brick ziegel red rot planter kuebel kerb bordstein
1142 1214 | wall | Brick block with white top | Ziegelblock mit weißer Abdeckung | Cube of red brick with a white top slab | Würfel aus rotem Ziegel mit weißer Deckplatte | brick ziegel red rot cube wuerfel planter kuebel
1145 | gate | Barrier with hazard-striped posts | Schranke mit Warnstreifenpfosten | Beam between two round posts painted with hazard stripes | Balken zwischen zwei runden Pfosten mit Warnstreifen | barrier schranke hazard warnstreifen posts pfosten
1147 | ruin | Collapsed ribbed roof | Eingestürztes Rippendach | Large low ribbed roof structure with holes broken into it | Große flache Rippendachkonstruktion mit eingebrochenen Löchern | roof dach collapsed eingestuerzt
1148 | tech_building | Dark panelled block | Dunkler verkleideter Block | Dark block with panelled walls and a rounded top edge | Dunkler Block mit verkleideten Wänden und gerundeter Oberkante | dark dunkel
1149 | statue | Spoked wheel frame | Speichenrad-Rahmen | Cube-like white frame with steel spokes radiating from a centre, like a giant wheel | Würfelartiger weißer Rahmen mit Stahlspeichen aus einer Mitte, wie ein riesiges Rad | wheel rad spokes speichen frame rahmen sculpture skulptur
1150 | tech_building | Grey two-tier block with sign | Grauer zweistufiger Block mit Schild | Grey block on a wider base with a small red sign | Grauer Block auf breiterem Sockel mit kleinem rotem Schild | sign schild red rot
1151 | shop | Dark block with red kanji sign | Dunkler Block mit roter Kanji-Schrift | Dark block with arched windows, a glowing white roof edge and a red kanji sign | Dunkler Block mit Bogenfenstern, leuchtend weißer Dachkante und rotem Kanji-Schild | kanji red rot neon arched bogen
1152 | industrial | Red corrugated block on stilts | Roter Wellblechblock auf Stelzen | Red corrugated block on a white platform with legs and a hazard-striped roof | Roter Wellblechblock auf weißer Plattform mit Beinen und gelb-schwarzem Dach | red rot corrugated wellblech stilts stelzen hazard warnstreifen
1156 1157 1158 1159 1160 1164 | building | Grey block with white roof edge | Grauer Block mit weißer Dachkante | Grey block with vents, a glowing white roof edge and some graffiti | Grauer Block mit Lüftungsgittern, leuchtend weißer Dachkante und etwas Graffiti | white weiss vents lueftung graffiti
1162 | building | White tiled block with white roof edge | Weiß gefliester Block mit weißer Dachkante | White tiled block with a glowing roof edge | Weiß gefliester Block mit leuchtender Dachkante | white weiss tiles fliesen
1165 | building | White block with arched windows | Weißer Block mit Bogenfenstern | Long white block with arched windows and a light band along the base | Langer weißer Block mit Bogenfenstern und Lichtband am Sockel | white weiss arched bogen
1175 | industrial | Grey hall with sloped side and hazard stripes | Graue Halle mit Schrägseite und Warnstreifen | Grey hall with a steep sloped side and hazard stripes along the top | Graue Halle mit steiler Schrägseite und Warnstreifen oben | hazard warnstreifen sloped schraeg
1176 | building | White block with slanted overhang | Weißer Block mit schrägem Überbau | White block whose upper part overhangs at a slant above a window band | Weißer Block, dessen Oberteil schräg über einem Fensterband auskragt | white weiss overhang auskragung
1177 1178 | lamp_post | | | | |
1180 1181 1225 | building | Dark block with arched windows and white roof edge | Dunkler Block mit Bogenfenstern und weißer Dachkante | Dark block with arched window recesses, a door and a glowing white roof edge | Dunkler Block mit Bogenfensternischen, Tür und leuchtend weißer Dachkante | arched bogen white weiss
1182 | pylon | Pillar with angled lamp | Pfeiler mit schräger Lampe | Tall pillar with an angled lamp housing at the top | Hoher Pfeiler mit schrägem Lampengehäuse oben | lamp lampe light licht
1183 1185 1184 | pylon | T-shaped support pillar | T-förmiger Stützpfeiler | Pillar with two angled side wings and a steel lattice head | Pfeiler mit zwei schrägen Seitenflügeln und Stahlgitterkopf | support stuetze lattice gitter
1188 | pylon | Dark stone column | Dunkle Steinsäule | Square column of dark stone | Quadratische Säule aus dunklem Stein | column saeule stone stein
1190 1228 | bunker | Low bunker with lit entrance | Flacher Bunker mit beleuchtetem Eingang | Low bunker with sloped sides and a lit entrance | Flacher Bunker mit schrägen Seiten und beleuchtetem Eingang | entrance eingang
1191 | industrial | Dark hall with hazard stripe | Dunkle Halle mit Warnstreifen | Dark panelled hall with a sloped roof, a hazard stripe and a small annex | Dunkle verkleidete Halle mit Schrägdach, Warnstreifen und kleinem Anbau | dark dunkel hazard warnstreifen
1192 | vent | Dark vent housing with red light | Dunkles Lüftungsgehäuse mit rotem Licht | Angled dark metal housing with a red glowing slot | Abgewinkeltes dunkles Metallgehäuse mit rot leuchtendem Schlitz | red rot dark dunkel
1193 | building | Curved dark building | Geschwungenes dunkles Gebäude | U-shaped dark building with rows of windows along its curved walls | U-förmiges dunkles Gebäude mit Fensterreihen an den geschwungenen Wänden | curved geschwungen u-shaped u-foermig dark dunkel
1194 | office_tower | Slim glass tower | Schlanker Glasturm | Very tall, slim tower with a blue glass window grid | Sehr hoher, schlanker Turm mit blauem Glasfensterraster | slim schlank glass glas blue blau
1195 1196 | rocket | Red and white rocket | Rot-weiße Rakete | Upright white rocket with a red band and a pointed dark nose | Aufrecht stehende weiße Rakete mit rotem Band und spitzer dunkler Nase | red rot white weiss
1200 1281 | obelisk | White obelisk | Weißer Obelisk | Tall white obelisk with a dark band near the base | Hoher weißer Obelisk mit dunklem Band nahe dem Sockel | white weiss
1201 | industrial | Grey stone hall with hazard stripe | Graue Steinhalle mit Warnstreifen | Grey stone hall with a sloped side and a hazard stripe along the top | Graue Steinhalle mit schräger Seite und Warnstreifen oben | stone stein hazard warnstreifen
1206 | pylon | Tapered pillar with sloped wall | Verjüngter Pfeiler mit schräger Mauer | Tapered pillar with a lit cap next to a sloped wall piece | Verjüngter Pfeiler mit Leuchtkappe neben einem schrägen Mauerstück | watchtower wachturm wall mauer
1212 | gate | Wall with gate opening | Mauer mit Toröffnung | Two sloped wall pieces with a low gateway between them | Zwei schräge Mauerstücke mit niedriger Durchfahrt dazwischen | wall mauer opening oeffnung
1217 | building | Long low building | Langes flaches Gebäude | Long low building with small windows and a white-lit roof edge | Langes flaches Gebäude mit kleinen Fenstern und weiß leuchtender Dachkante | barracks baracke long lang
1218 | building | White octagonal building with sloped wings | Weißer achteckiger Bau mit schrägen Flügeln | White octagonal building with sloping side wings and a light band | Weißer achteckiger Bau mit schrägen Seitenflügeln und Lichtband | white weiss octagonal achteckig
1220 | building | Stepped white block with window strips | Gestufter weißer Block mit Fensterstreifen | Long white block stepping up in tiers, with dark window strips | Langer weißer Block in Stufen, mit dunklen Fensterstreifen | white weiss stepped gestuft
1221 | building | Ribbed block on stilts | Gerippter Block auf Stelzen | Grey ribbed block raised on short legs with a red-striped underside | Grauer gerippter Block auf kurzen Beinen mit rot gestreifter Unterseite | stilts stelzen ribbed gerippt
1224 1231 | building | White twin hall with striped roof | Weiße Doppelhalle mit gestreiftem Dach | Two joined white halls with yellow-black stripes along the roof edges | Zwei verbundene weiße Hallen mit gelb-schwarzen Streifen an den Dachkanten | white weiss twin doppel hazard warnstreifen
1226 1227 | building | Grey block with hazard-striped corner | Grauer Block mit Warnstreifen-Ecke | Grey two-part block with a hazard-striped corner panel and graffiti | Grauer zweiteiliger Block mit gelb-schwarzer Eckplatte und Graffiti | hazard warnstreifen graffiti
1229 | tech_building | Grey two-tier block | Grauer zweistufiger Block | Grey block on a wider base | Grauer Block auf breiterem Sockel |
1230 | building | Blue hall with window band | Blaue Halle mit Fensterband | Blue riveted hall with a band of glowing blue windows | Blaue genietete Halle mit Band aus leuchtend blauen Fenstern | blue blau windows fenster
1234 | building | Grey stone hall with stairs | Graue Steinhalle mit Treppe | Grey stone hall with a sloped front and stairs up to the entrance | Graue Steinhalle mit schräger Front und Treppe zum Eingang | stone stein stairs treppe
1235 | machine | Spiral conveyor between two machines | Spiralförderer zwischen zwei Maschinen | Long spiral screw stretched between two small machines | Lange Spiralschnecke zwischen zwei kleinen Maschinen | spiral spirale conveyor foerderband screw schnecke drill bohrer
1243 | industrial | Machine block with blue lights | Maschinenblock mit blauen Lichtern | Block with a ribbed pyramid top, lattice frames, blue lights and hazard-striped corners | Block mit geripptem Pyramidenaufsatz, Gitterrahmen, blauen Lichtern und gelb-schwarzen Ecken | machine maschine pyramid pyramide hazard warnstreifen blue blau
1248 | prop | Hexagonal ring frame | Sechseckiger Ringrahmen | Open hexagonal frame standing upright, like a gate ring | Offener sechseckiger Rahmen, aufrecht stehend wie ein Torring | hexagon sechseck ring frame rahmen portal
1249 1254 | gate | Grey stone gatehouse | Graues Steintorhaus | Massive grey stone building with a tall archway between two wings | Massives graues Steingebäude mit hohem Durchgang zwischen zwei Flügeln | gatehouse torhaus arch bogen stone stein
1250 1252 1253 | pylon | Tall T-shaped support pillar | Hoher T-förmiger Stützpfeiler | Tall dark pillar with angled side wings and a steel lattice head | Hoher dunkler Pfeiler mit schrägen Seitenflügeln und Stahlgitterkopf | support stuetze lattice gitter lamp lampe
1251 | warehouse | Large warehouse with roof grid | Große Lagerhalle mit Dachraster | Large low hall whose roof is divided into a grid of raised square panels | Große flache Halle, deren Dach in ein Raster erhöhter quadratischer Felder geteilt ist | grid raster large gross
1255 | building | Cross-shaped white tower block | Kreuzförmiger weißer Turmblock | Cluster of white tiled towers arranged in a cross | Gruppe weiß gefliester Türme in Kreuzform | cross kreuz white weiss tiles fliesen
1257 1258 | tower | Tall white octagonal building | Hoher weißer achteckiger Bau | Tall white octagonal building with sloped side wings and light bands | Hoher weißer achteckiger Bau mit schrägen Seitenflügeln und Lichtbändern | white weiss octagonal achteckig
1259 1260 | building | White octagonal building with sloped wings | Weißer achteckiger Bau mit schrägen Flügeln | White octagonal building with sloping side wings and a light band | Weißer achteckiger Bau mit schrägen Seitenflügeln und Lichtband | white weiss octagonal achteckig
1261 | building | White corner block with window strips | Weißer Eckblock mit Fensterstreifen | White two-part block with a cut corner and vertical window strips | Weißer zweiteiliger Block mit abgeschrägter Ecke und senkrechten Fensterstreifen | white weiss windows fenster
1262 | ramp | Ramp with lit markings | Rampe mit Leuchtmarkierung | Sloped deck with yellow lit centre markings and small lights along the sides | Schräge Fahrbahn mit gelb leuchtender Mittelmarkierung und kleinen Lichtern an den Seiten | ramp rampe lights lichter yellow gelb landing landebahn
1263 | statue | Statue: man holding a red ball | Statue: Mann hält rote Kugel | Thin figure standing upright and holding a red ball over its head with both arms | Dünne Figur steht aufrecht und hält eine rote Kugel mit beiden Armen über den Kopf | man person figure holds holding raises lifts ball sphere globe orb red mann mensch figur haelt halten hebt kugel ball globus rot atlas
1264 1265 1294 | fence | | | | |
1266 | tech_building | Building with BULLFROG sign | Gebäude mit BULLFROG-Schild | Grey building with large white BULLFROG lettering on the side and a white ground floor | Graues Gebäude mit großer weißer BULLFROG-Schrift an der Seite und weißem Erdgeschoss | bullfrog logo lettering schriftzug
1268 1431 | debris | Broken concrete chunk | Betonbrocken | Large broken piece of grey concrete | Großer zerbrochener Brocken aus grauem Beton | rubble truemmer concrete beton chunk brocken rock fels
1269 1274 | walkway | Platform with ribbed railings | Plattform mit gerippten Geländern | Raised platform with ribbed steel railings and steps | Erhöhte Plattform mit gerippten Stahlgeländern und Stufen | platform plattform railing gelaender
1271 1282 | fence_corner | White picket fence corner | Weiße Lattenzaun-Ecke | Corner of a white picket fence with some slats painted blue | Ecke eines weißen Lattenzauns, einige Latten blau gestrichen | picket white latten weiss blue blau
1275 | platform | Low platform with ribbed rails | Flache Plattform mit gerippten Rändern | Low square platform edged with ribbed steel rails | Flache quadratische Plattform mit gerippten Stahlrändern | platform plattform ribbed gerippt
1276 | warehouse | Hangar on red-striped feet | Hangar auf rot gestreiften Füßen | Low flat building with a ribbed roof on pink feet with red-white stripes | Flaches Gebäude mit geripptem Dach auf rosa Füßen mit rot-weißen Streifen | red rot pink rosa stripes streifen
1277 | platform | Flat dark metal platform | Flache dunkle Metallplattform | Square low platform of dark riveted metal | Quadratische flache Plattform aus dunklem genietetem Metall | metal metall dark dunkel
1279 | fence | Low white picket fence | Niedriger weißer Lattenzaun | Low white picket fence with pointed slats | Niedriger weißer Lattenzaun mit spitzen Latten | picket white wood latten lattenzaun weiss holz gartenzaun low niedrig
1284 | residential | Dark tower with pale window grid | Dunkler Turm mit hellem Fensterraster | Tall dark block with a grid of pale windows | Hoher dunkler Block mit einem Raster heller Fenster | dark dunkel windows fenster
1286 | neon_sign | GOKURAKU sign box | GOKURAKU-Leuchtkasten | Green GOKURAKU neon lettering on a lattice box | Grüne GOKURAKU-Leuchtschrift auf einem Gitterkasten | gokuraku green gruen
1291 | wall | Slanted riveted wall panel | Schräge genietete Wandplatte | Dark slanted panel with rivets along the edges, standing on the ground | Dunkle schräge Platte mit Nieten an den Rändern, auf dem Boden stehend | panel platte rivets nieten slanted schraeg
1292 1304 | house | Small dark hut | Kleine dunkle Hütte | Small dark metal hut with a curved roof and windows | Kleine dunkle Metallhütte mit gewölbtem Dach und Fenstern | hut huette dark dunkel
1295 | office_tower | Dark tower on four feet | Dunkler Turm auf vier Füßen | Tall dark octagonal tower with vertical window strips on four splayed feet | Hoher dunkler achteckiger Turm mit senkrechten Fensterstreifen auf vier gespreizten Füßen | dark dunkel octagonal achteckig feet fuesse
1297 | house | Small dark hut | Kleine dunkle Hütte | Small dark metal hut with a curved roof | Kleine dunkle Metallhütte mit gewölbtem Dach | hut huette dark dunkel
1298 | ruin | Tipped-over dark hut | Umgekippte dunkle Hütte | Small dark hut lying tilted on its side | Kleine dunkle Hütte, schräg auf der Seite liegend | hut huette tilted gekippt fallen umgefallen
1306 1308 1312 1310 1313 1349 | walkway | Deck piece with ribbed side rails | Deckstück mit gerippten Seitenwänden | Straight flat deck with ribbed steel rails along the sides | Gerades flaches Deckstück mit gerippten Stahlwänden an den Seiten | deck ribbed gerippt kit baukasten
1309 1311 1347 1331 1332 1337 | ramp | Ramp piece with ribbed side rails | Rampenstück mit gerippten Seitenwänden | Sloping deck with ribbed steel side rails | Ansteigendes Deckstück mit gerippten Stahlseitenwänden | deck ribbed gerippt kit baukasten slope schraege
1333 1338 1342 1340 1356 | walkway | Deck corner piece with ribbed rails | Deck-Eckstück mit gerippten Wänden | Flat deck piece with ribbed steel rails on one or two sides | Flaches Deckstück mit gerippten Stahlwänden an einer oder zwei Seiten | deck corner ecke ribbed gerippt kit baukasten
1343 | platform | Flat metal deck plate | Flache Metalldeckplatte | Thin square deck plate of riveted metal | Dünne quadratische Deckplatte aus genietetem Metall | plate platte deck
1314 | prop | BULLFROG speaker box | BULLFROG-Lautsprecherbox | Black box with BULLFROG lettering on top and two round glowing speakers | Schwarze Box mit BULLFROG-Schrift oben und zwei runden leuchtenden Lautsprechern | bullfrog speaker lautsprecher jukebox music musik box
1317 | ruin | Toppled ribbed tower | Umgestürzter gerippter Turm | Ribbed tower block lying tilted at a steep angle | Gerippter Turmblock, steil schräg liegend | toppled umgestuerzt leaning schief
1336 | tower | Dark stone tower with pyramid roof | Dunkler Steinturm mit Pyramidendach | Square tower of dark stone bands with a pointed pyramid roof | Quadratischer Turm aus dunklen Steinbändern mit spitzem Pyramidendach | stone stein pyramid pyramide dark dunkel
1346 | ruin | Leaning stone tower | Schiefer Steinturm | Dark stone tower with a pyramid roof, leaning to one side | Dunkler Steinturm mit Pyramidendach, zur Seite geneigt | leaning schief stone stein pyramid pyramide
1327 | wall | Concrete barrier with lights | Betonsperre mit Lichtern | Concrete block with one slanted face and two small lights on top | Betonblock mit einer schrägen Seite und zwei kleinen Lichtern oben | barrier sperre lights lichter
1329 | fence_corner | | | | |
1330 | neon_sign | BULLFROG sign with slatted panel | BULLFROG-Schild mit Lamellentafel | Dark slatted panel with BULLFROG lettering between two stone pillars | Dunkle Lamellentafel mit BULLFROG-Schrift zwischen zwei Steinpfeilern | bullfrog logo
1334 1344 1354 | building | Dark stone block | Dunkler Steinblock | Block of dark banded stone with a flat roof | Block aus dunklen Steinbändern mit Flachdach | stone stein dark dunkel
1335 | pylon | Dark riveted post | Dunkler genieteter Pfosten | Short octagonal post of dark riveted metal | Kurzer achteckiger Pfosten aus dunklem genietetem Metall | post pfosten riveted genietet
1339 | building | Dark stacked block on splayed base | Dunkler Stapelblock auf gespreiztem Sockel | Three stacked dark blocks on a splayed base | Drei gestapelte dunkle Blöcke auf gespreiztem Sockel | dark dunkel stacked gestapelt
1341 1350 | building | Dark stone block on legs | Dunkler Steinblock auf Beinen | Block of dark banded stone raised on short legs | Block aus dunklen Steinbändern auf kurzen Beinen | stone stein legs beine stilts stelzen
1345 | building | Dark stone hall with hipped roof | Dunkle Steinhalle mit Walmdach | Dark stone hall with a hipped roof and steps at the entrance | Dunkle Steinhalle mit Walmdach und Stufen am Eingang | stone stein hipped walmdach
1353 | tower | Dark stone block with pyramid roof | Dunkler Steinblock mit Pyramidendach | Block of dark banded stone with a pyramid roof | Block aus dunklen Steinbändern mit Pyramidendach | stone stein pyramid pyramide
1357 | building | Dark block with arched windows and white roof edge | Dunkler Block mit Bogenfenstern und weißer Dachkante | Dark block with arched window recesses and a glowing white roof edge | Dunkler Block mit Bogenfensternischen und leuchtend weißer Dachkante | arched bogen white weiss
1358 | platform | Flat grid floor plate | Flache Gitterbodenplatte | Thin square plate of metal grid flooring | Dünne quadratische Platte aus Gitterrost | grid gitter rost floor boden
1359 1360 | walkway | Elevated deck piece with post | Erhöhtes Deckstück mit Pfosten | Small deck with ribbed rails floating above a short separate post | Kleines Deckstück mit gerippten Wänden über einem kurzen einzelnen Pfosten | deck elevated erhoeht post pfosten
1361 | walkway | Deck piece with high ribbed walls | Deckstück mit hohen gerippten Wänden | Short deck between two high ribbed steel walls | Kurzes Deckstück zwischen zwei hohen gerippten Stahlwänden | deck ribbed gerippt
1362 | wall | Dark wall corner with arched recesses | Dunkle Mauerecke mit Bogennischen | Two dark wall panels with arched recesses meeting at a corner | Zwei dunkle Wandplatten mit Bogennischen, die eine Ecke bilden | dark dunkel arched bogen corner ecke
1363 1370 | building | Dark low hall | Dunkle flache Halle | Dark riveted hall with arched wall recesses and a flat roof | Dunkle genietete Halle mit Bogennischen und Flachdach | dark dunkel arched bogen
1367 1374 | pylon | Thin metal post | Dünner Metallpfosten | Tall thin square post of metal | Hoher dünner quadratischer Metallpfosten | post pfosten
1368 | road_bridge | | | | |
1369 1372 | walkway | Walkway network | Stegnetz | Network of narrow walkways with railings, ramps and bends | Netz aus schmalen Stegen mit Geländern, Rampen und Knicken | network netz railing gelaender ramps rampen
1371 | walkway | Curved elevated walkway with huts | Geschwungener Hochsteg mit Hütten | Curved elevated walkway carrying two small huts | Geschwungener Hochsteg mit zwei kleinen Hütten darauf | curved geschwungen elevated erhoeht huts huetten
1373 | walkway | Long walkway with ramps | Langer Steg mit Rampen | Long straight walkway with railings and ramps at both ends | Langer gerader Steg mit Geländern und Rampen an beiden Enden | long lang ramps rampen
1375 1376 1377 1378 1379 1381 | walkway | Angled walkway | Abgewinkelter Steg | Long low walkway with railings bending round in an L or U shape | Langer niedriger Steg mit Geländern, der in L- oder U-Form abknickt | l-shaped l-foermig u-shaped u-foermig railing gelaender
1380 | platform | Walled platform with central hut | Ummauerte Plattform mit Hütte | Square platform edged with ribbed walls with a small white-roofed hut in the middle | Quadratische Plattform mit gerippten Randwänden und kleiner Hütte mit weißem Dach in der Mitte | hut huette walled ummauert
1385 | wall | Orange-black striped barrier | Orange-schwarz gestreifte Absperrung | Barrier panel with orange and black stripes | Absperrtafel mit orange-schwarzen Streifen | orange black schwarz stripes streifen barrier absperrung warning warnung
1387 | ramp | Sloped deck with side wall | Schräges Deck mit Seitenwand | Sloping metal deck with a side wall | Ansteigendes Metalldeck mit Seitenwand | slope schraege
1388 | machine | Scissor lift platform | Scherenhubtisch | Metal platform on X-shaped scissor legs | Metallplattform auf X-förmigen Scherenbeinen | scissor lift hubtisch hebebuehne elevator aufzug
1396 | prop | Pair of triangular fins | Paar dreieckiger Finnen | Two thin triangular fins standing apart | Zwei dünne dreieckige Finnen, einzeln stehend | fins finnen triangle dreieck
1397 1408 1409 1404 | building | Lit sloped canopy | Beleuchtetes schräges Vordach | Sloped canopy of glowing white panels under a box-shaped top | Schräges Vordach aus leuchtend weißen Feldern unter einem kastenförmigen Aufsatz | canopy vordach light licht glowing leuchtend skylight oberlicht
1398 1400 | pipe | Bent duct | Gebogener Kanal | Angled square duct of blue-grey metal | Abgewinkelter eckiger Kanal aus blaugrauem Metall | duct kanal bent gebogen
1399 1403 1401 | building | Sloped blue tiled roof with vent box | Schräges blaues Fliesendach mit Lüftungskasten | Sloping roof of blue tiles with a vented box along the ridge | Schräges Dach aus blauen Fliesen mit Lüftungskasten am First | roof dach blue blau tiles fliesen vent lueftung
1406 | bridge | Short bridge deck | Kurzes Brückendeck | Short metal deck on sloping supports | Kurzes Metalldeck auf schrägen Stützen | deck
1407 | bridge | Short bridge deck | Kurzes Brückendeck | Short metal deck on sloping supports | Kurzes Metalldeck auf schrägen Stützen | deck
1411 | antenna | Cluster of lattice pylons with red lights | Gruppe von Gittermasten mit roten Lichtern | Four tall dark steel lattice pylons joined at the top, with red warning lights | Vier hohe dunkle Stahlgittermasten, oben verbunden, mit roten Warnlichtern | pylons masten lattice gitter red rot lights lichter warning warnung
1414 1419 | building | Lit sloped canopy | Beleuchtetes schräges Vordach | Sloped canopy of glowing white panels under a box-shaped top | Schräges Vordach aus leuchtend weißen Feldern unter einem kastenförmigen Aufsatz | canopy vordach light licht glowing leuchtend skylight oberlicht
1415 1426 | ruin | Collapsed canopy frame | Eingestürztes Vordachgerüst | Broken sloped canopy with its lattice frame collapsing | Zerbrochenes schräges Vordach mit einstürzendem Gittergerüst | collapsed eingestuerzt canopy vordach lattice gitter
1418 1420 1423 | machine | Box on scissor legs | Kasten auf Scherenbeinen | Long vented box carried by X-shaped scissor legs | Langer Kasten mit Lüftungsschlitzen auf X-förmigen Scherenbeinen | scissor schere lift hubtisch
1425 | tower | Small stacked octagonal tower | Kleiner achteckiger Stapelturm | Narrow tower of stacked octagonal drums | Schmaler Turm aus gestapelten achteckigen Trommeln | octagonal achteckig stacked gestapelt
1427 | wall | Riveted wall panel | Genietete Wandplatte | Thick dark metal wall panel with rivets along the top | Dicke dunkle Metallwandplatte mit Nieten entlang der Oberkante | riveted genietet panel platte
1428 | girders | Ribbed steel beam | Gerippter Stahlträger | Long horizontal ribbed steel beam | Langer waagerechter gerippter Stahlträger | beam traeger ribbed gerippt
1429 | tower | Octagonal watchtower | Achteckiger Wachturm | Octagonal lookout room with a slatted roof on a ribbed pillar | Achteckiger Aussichtsraum mit Lamellendach auf geripptem Pfeiler | watchtower wachturm lookout aussicht
1430 | building | Grey stone hall with stairs | Graue Steinhalle mit Treppe | Light grey stone hall with a sloped front and stairs up to the entrance | Hellgraue Steinhalle mit schräger Front und Treppe zum Eingang | stone stein stairs treppe
1436 | building | Ribbed block on stilts | Gerippter Block auf Stelzen | Grey ribbed block raised on short legs with a red-striped underside | Grauer gerippter Block auf kurzen Beinen mit rot gestreifter Unterseite | stilts stelzen ribbed gerippt
1438 | sign_board | Damaged signboard on stand | Beschädigte Tafel auf Gestell | Dark slanted board with a torn face on steel legs, one panel fallen | Dunkle schräge Tafel mit zerrissener Fläche auf Stahlbeinen, ein Teil heruntergefallen | damaged beschaedigt broken kaputt
1439 1440 | office_block | Block with two sloped window bands | Block mit zwei schrägen Fensterbändern | Block with two bands of glowing white windows set into sloping walls | Block mit zwei Bändern leuchtend weißer Fenster in schrägen Wänden | sloped schraeg white weiss
1441 | industrial | Hall with sloped roof and emblem | Halle mit Schrägdach und Emblem | Grey hall with steep sloped sides, a round emblem and hazard stripes along the top | Graue Halle mit steilen Schrägseiten, rundem Emblem und Warnstreifen oben | emblem logo sloped schraeg hazard warnstreifen
1444 | tank | Octagonal riveted drum | Achteckige genietete Trommel | Low octagonal building of dark riveted metal | Niedriger achteckiger Bau aus dunklem genietetem Metall | octagonal achteckig riveted genietet drum trommel
0014 | temple | | | | |
0033 | platform | Wooden deck with steps | Holzdeck mit Stufen | Raised wooden deck on posts with a flight of steps | Erhöhtes Holzdeck auf Pfosten mit Treppe | wood holz deck steps stufen
0788 0789 0935 0951 | debris | Wreckage fragments | Wrackteile | Loose fragments of torn metal floating apart | Lose, auseinanderfliegende Fetzen aus zerrissenem Metall | fragments fetzen torn zerrissen
0380 | walkway | Square walkway frame | Quadratischer Stegrahmen | Square frame of narrow walkways with arms reaching out | Quadratischer Rahmen aus schmalen Stegen mit abgehenden Armen | square quadratisch frame rahmen grating gitterrost
0791 | sign_board | Light grey signboard on stand | Hellgraue Tafel auf Gestell | Slanted light grey board on steel lattice legs | Schräge hellgraue Tafel auf Stahlgitterbeinen |
0569 | office_block | Courtyard block with lit windows | Hofblock mit Leuchtfenstern | Square block around an open courtyard, walls covered in lit windows | Quadratischer Block um einen offenen Innenhof, Wände voller heller Fenster | courtyard innenhof square quadratisch ring
0607 | office_block | Ring of window blocks | Ring aus Fensterblöcken | Ring of angular blocks with lit window bands around a courtyard | Ring aus kantigen Blöcken mit hellen Fensterbändern um einen Innenhof | courtyard innenhof ring
0992 | office_block | Curved block with lit windows | Geschwungener Block mit Leuchtfenstern | U-shaped curved block whose walls are covered in lit windows | U-förmig geschwungener Block, dessen Wände voller heller Fenster sind | curved geschwungen u-shaped u-foermig
0761 | building | Long hall with triple roof | Lange Halle mit Dreifachdach | Long hall with three sloped roof sections | Lange Halle mit drei schrägen Dachabschnitten | hall halle long lang
0784 | ramp | Ramp piece with ribbed side rails | Rampenstück mit gerippten Seitenwänden | Sloping deck with ribbed steel side rails | Ansteigendes Deckstück mit gerippten Stahlseitenwänden | deck ribbed gerippt slope schraege
0889 0963 | temple | Temple complex | Tempelanlage | Group of halls with blue tiled roofs and upswept ridges around courtyards | Gruppe von Hallen mit blauen Ziegeldächern und hochgezogenen Firsten um Innenhöfe | complex anlage group gruppe courtyard innenhof
1039 | walkway | Short walkway piece | Kurzes Stegstück | Short piece of walkway with a railing | Kurzes Stegstück mit Geländer | railing gelaender
1042 | building | Grey tiled block with stairs | Grau gefliester Block mit Treppe | Grey patterned block with a sheltered entrance and an outside staircase | Grau gemusterter Block mit überdachtem Eingang und Außentreppe | stairs treppe tiles fliesen
1045 | building | Grey block with hipped top | Grauer Block mit Walmdach | Grey block with a patterned hipped top | Grauer Block mit gemustertem Walmdach | hipped walmdach
1155 | building | Grey block with white roof edge | Grauer Block mit weißer Dachkante | Grey block with vents and a glowing white roof edge | Grauer Block mit Lüftungsgittern und leuchtend weißer Dachkante | white weiss vents lueftung
1421 1422 1424 | tower | Stacked tower with bent exhaust pipe | Stapelturm mit gebogenem Abgasrohr | Tower of stacked octagonal drums topped by a bent exhaust pipe | Turm aus gestapelten achteckigen Trommeln mit gebogenem Abgasrohr oben | chimney schornstein exhaust abgas pipe rohr octagonal achteckig
0450 0498 | wall | Curved glass grid wall | Gebogene Glasrasterwand | Part of a round wall of blue glass grid panels | Teil einer runden Wand aus blauen Glasrasterplatten | glass glas grid raster curved gebogen
0458 | dome | Glass dome floor | Glaskuppel-Boden | Flat round floor of glass grid panels | Flacher runder Boden aus Glasrasterplatten | glass glas floor boden round rund
0516 | wall | Broken glass grid panel | Zerbrochene Glasrasterplatte | Remains of a glass grid panel, only a few bars left | Reste einer Glasrasterplatte, nur ein paar Streben übrig | broken kaputt glass glas grid raster
0513 0530 | wall | Glass grid panel | Glasrasterplatte | Flat panel of blue glass grid | Flache Platte aus blauem Glasraster | glass glas grid raster blue blau
0501 | container | White slatted crate | Weiße Lattenkiste | Cube-shaped crate of white slats | Würfelförmige Kiste aus weißen Latten | white weiss crate kiste slats latten
0521 | debris | Ribbed metal sheet | Geriffeltes Blech | Thin ribbed metal sheet lying at an angle | Dünnes geriffeltes Blech, schräg liegend | sheet blech ribbed geriffelt
0523 0525 | pylon | Hexagonal post | Sechseckiger Pfosten | Grey hexagonal post with a pointed top | Grauer sechseckiger Pfosten mit spitzem Kopf | hexagon sechseck post pfosten bollard poller
0524 0526 | wall | Grey wall piece | Graues Wandstück | Short upright grey wall piece | Kurzes aufrechtes graues Wandstück | wall wand
0527 | building | Glass booth | Glaskabine | Hexagonal booth of dark glass | Sechseckige Kabine aus dunklem Glas | glass glas booth kabine hexagon sechseck
0528 | ruin | Remains of a house wall | Reste einer Hauswand | Two grey walls meeting at a corner, with a door and a window | Zwei graue Wände, die eine Ecke bilden, mit Tür und Fenster | walls waende door tuer window fenster
0529 | platform | Low slab with sloped edges | Flache Platte mit schrägen Kanten | Low grey slab with sloped edges | Flache graue Platte mit schrägen Kanten | slab platte
1197 | rotor | Four-blade rotor | Vierblattrotor | Large white rotor with four long blades | Großer weißer Rotor mit vier langen Blättern | four vier blades blaetter windmill windrad
1432 | office_tower | Tower with lit window columns on four feet | Turm mit Leuchtfenstersäulen auf vier Füßen | Tall octagonal tower with columns of lit windows and white bands, on four splayed feet | Hoher achteckiger Turm mit Säulen heller Fenster und weißen Bändern, auf vier gespreizten Füßen | octagonal achteckig feet fuesse
1433 | office_block | White block with window bands | Weißer Block mit Fensterbändern | White block with three continuous window bands | Weißer Block mit drei durchgehenden Fensterbändern | white weiss
1434 | ruin | Ruined stepped block | Zerstörter Stufenblock | Long dark stepped block with window strips, walls cracked and blackened | Langer dunkler gestufter Block mit Fensterstreifen, Wände gerissen und geschwärzt | stepped gestuft cracked rissig
0053 0194 | billboard | | | | |
0297 0601 0841 0913 | billboard | Video billboard between stone pillars | Videowand zwischen Steinpfeilern | Large screen between two stone pillars with BULLFROG lettering along the bottom | Großer Bildschirm zwischen zwei Steinpfeilern mit BULLFROG-Schrift am unteren Rand | bullfrog pillars pfeiler stone stein
0916 0918 | billboard | Large freestanding video screen | Große freistehende Videowand | Large flat screen slab standing on its own | Große flache Bildschirmplatte, freistehend | freestanding freistehend
0993 1167 | office_block | Office block on pyramid base with roof screen | Bürohaus auf Pyramidensockel mit Dachbildschirm | Office block with cream window bands on a blue stepped pyramid base, with a video screen on top | Bürohaus mit cremefarbenen Fensterbändern auf blauem gestuftem Pyramidensockel, oben ein Bildschirm | pyramid pyramide screen bildschirm video
1198 | billboard | Narrow video billboard | Schmale Videowand | Tall narrow screen in a frame with a small hazard-striped post | Hoher schmaler Bildschirm im Rahmen mit kleinem Warnstreifenpfosten | narrow schmal
1202 | billboard | Dark block with screen walls | Dunkler Block mit Bildschirmwänden | Dark riveted block whose walls are video screens | Dunkler genieteter Block, dessen Wände Bildschirme sind | screen bildschirm block
1366 | billboard | Blue block with screen | Blauer Block mit Bildschirm | Blue riveted block carrying a video screen | Blauer genieteter Block mit Bildschirm | screen bildschirm blue blau block
1267 | billboard | Shop with rooftop video screen | Laden mit Bildschirm auf dem Dach | Shop with a blue neon front and a BULLFROG-framed video screen on the roof | Laden mit blauer Leuchtfront und BULLFROG-gerahmtem Bildschirm auf dem Dach | shop laden neon blue blau bullfrog rooftop dach
1278 | billboard | Building with rooftop screen and red sign | Gebäude mit Dachbildschirm und rotem Schild | Dark building with a red kanji neon sign and a video screen on the roof | Dunkles Gebäude mit roter Kanji-Leuchtschrift und Bildschirm auf dem Dach | kanji red rot neon rooftop dach bullfrog
0007 0292 0308 | gate | Checkpoint gate | Kontrolltor | Low wall with a gatehouse at each end and a lit passage for vehicles between them | Niedrige Mauer mit je einem Torhaus an den Enden und beleuchteter Durchfahrt dazwischen | checkpoint kontrollpunkt gatehouse torhaus lights lichter
0142 0833 0839 1199 | dome | Ribbed metal dome | Gerippte Metallkuppel | Hemispherical dome of ribbed metal panels | Halbkugelförmige Kuppel aus gerippten Metallplatten | metal metall ribbed gerippt
1179 | dome | Small ribbed dome | Kleine gerippte Kuppel | Small low dome of ribbed metal | Kleine flache Kuppel aus geripptem Metall | small klein metal metall
1046 | dome | Dark glass dome | Dunkle Glaskuppel | Hemispherical dome of dark blue glass | Halbkugelförmige Kuppel aus dunkelblauem Glas | glass glas dark dunkel blue blau
1386 | dome | Lattice dome frame | Gitterkuppel-Gerüst | Open dome frame of crossing steel lattice ribs | Offenes Kuppelgerüst aus sich kreuzenden Stahlgitterrippen | lattice gitter frame geruest cage kaefig
1395 | dome | White dome | Weiße Kuppel | Smooth white hemispherical dome | Glatte weiße Halbkugelkuppel | white weiss smooth glatt
0055 0909 1205 | gun | | | Box-shaped gun turret with yellow-black hazard stripes and two long barrels | Kastenförmiger Geschützturm mit gelb-schwarzen Warnstreifen und zwei langen Rohren | hazard warnstreifen twin barrel doppelrohr
0465 | rotor | Rotating machine block | Rotierender Maschinenblock | Tilted block of dark machinery that spins as a rotor | Schräg stehender Block aus dunkler Maschinerie, der sich als Rotor dreht | machine maschine spinning drehend
1280 | rotor | Four-blade rotor | Vierblattrotor | Large white rotor with four long blades | Großer weißer Rotor mit vier langen Blättern | four vier blades blaetter windmill windrad
0198 | station | | | Raised station platform with a flat roof, stairs and hazard stripes | Erhöhter Bahnsteig mit Flachdach, Treppen und Warnstreifen |
0056 0057 0058 0246 0247 0248 0249 0250 0251 0252 0253 0254 0255 0256 0258 | road | | | Short piece of elevated roadway with a lit marker in the middle and blue lamps at both ends | Kurzes Hochstraßenstück mit Leuchtmarkierung in der Mitte und blauen Lampen an beiden Enden | lights lichter lamps lampen
0259 0261 0262 0263 0264 0075 0228 0257 1139 | road | | | Short piece of elevated roadway with a lit marker in the middle and blue lamps at both ends | Kurzes Hochstraßenstück mit Leuchtmarkierung in der Mitte und blauen Lampen an beiden Enden | lights lichter lamps lampen
0064 0065 0066 0085 0087 0632 0633 0634 0635 0638 0639 0640 0641 0642 0643 0644 0645 0646 0647 0648 0649 0650 0653 0654 0655 0656 0705 | tube | Glass shuttle tube segment | Glasröhrensegment | Short segment of an angular glass transport tube with dark frame bars | Kurzes Segment einer kantigen gläsernen Transportröhre mit dunklen Rahmenstreben | segment segment
0706 0715 0716 0717 0718 0719 0721 1256 1348 1383 1384 1389 1390 1391 1392 1393 1394 1405 1410 1442 1443 0086 0088 0714 0720 1402 | tube | Glass shuttle tube segment | Glasröhrensegment | Short segment of an angular glass transport tube with dark frame bars | Kurzes Segment einer kantigen gläsernen Transportröhre mit dunklen Rahmenstreben | segment segment
0034 0038 0149 0151 0152 0153 | track | Monorail track piece | Schwebebahn-Gleisstück | Short dark track deck with a sloping support panel, part of an elevated monorail | Kurzes dunkles Gleisdeck mit schräger Stützplatte, Teil einer Schwebebahn |
0061 0062 0116 0141 | track | Monorail track piece with mast | Schwebebahn-Gleisstück mit Mast | Short dark track deck with a sloping support panel and a thin mast | Kurzes dunkles Gleisdeck mit schräger Stützplatte und dünnem Mast | mast antenna antenne
0172 0178 0561 0283 0285 0286 0287 0288 0564 | track | Monorail track piece with mast | Schwebebahn-Gleisstück mit Mast | Short dark track deck with a sloping support panel and a thin mast or fin | Kurzes dunkles Gleisdeck mit schräger Stützplatte und dünnem Mast oder Finne | mast antenna antenne fin finne
0196 0241 | track | Tall monorail mast | Hoher Schwebebahnmast | Very tall thin mast rising from a small base block | Sehr hoher dünner Mast auf kleinem Sockelblock | mast pole stange tall hoch
0313 0780 | track | Monorail track piece with long strut | Schwebebahn-Gleisstück mit langer Strebe | Short track deck with a long diagonal strut | Kurzes Gleisdeck mit langer schräger Strebe | strut strebe diagonal
0318 0345 0366 0367 0369 0796 0797 0798 0799 0806 0807 | track | Monorail track piece with wedge support | Schwebebahn-Gleisstück mit Keilstütze | Short track deck carried by a triangular wedge support | Kurzes Gleisdeck auf dreieckiger Keilstütze | wedge keil support stuetze triangle dreieck
0176 0328 0593 0595 0821 0822 0320 0384 0415 0416 0417 0663 | track | Monorail track piece | Schwebebahn-Gleisstück | Short dark track deck with a sloping riveted side panel, part of an elevated monorail | Kurzes dunkles Gleisdeck mit schräger genieteter Seitenplatte, Teil einer Schwebebahn |
0901 0928 0930 | track | Monorail track piece with long strut | Schwebebahn-Gleisstück mit langer Strebe | Short track deck with a long diagonal strut | Kurzes Gleisdeck mit langer schräger Strebe | strut strebe diagonal
0929 0931 0964 0980 0982 0983 0985 0986 0987 0988 0989 0990 0997 0998 0999 1000 1001 1002 1003 1118 1144 1146 1168 1172 | track | Monorail track piece | Schwebebahn-Gleisstück | Short dark track deck with a sloping riveted side panel, part of an elevated monorail | Kurzes dunkles Gleisdeck mit schräger genieteter Seitenplatte, Teil einer Schwebebahn |
1004 1169 1170 1171 1173 1174 | track | Monorail track piece with wedge support | Schwebebahn-Gleisstück mit Keilstütze | Short track deck carried by a triangular wedge support | Kurzes Gleisdeck auf dreieckiger Keilstütze | wedge keil support stuetze triangle dreieck
1103 1116 1127 | track | Monorail track piece with fin | Schwebebahn-Gleisstück mit Finne | Short track deck with a tall pointed fin | Kurzes Gleisdeck mit hoher spitzer Finne | fin finne spike spitze
"""


def parse():
    labels = {}
    for line in LABEL_TEXT.strip().splitlines():
        line = line.strip()
        if not line or line.startswith("#"):
            continue
        f = [x.strip() for x in line.split("|")]
        while len(f) < 7:
            f.append("")
        ids, kind, n_en, n_de, d_en, d_de, tags = f[:7]
        for n in ids.split():
            oid = "swo_" + n
            if oid in labels:
                raise ValueError(f"{oid} doppelt beschriftet")
            labels[oid] = (kind, n_en, n_de, d_en, d_de, tags)
    return labels


LABELS = parse()
