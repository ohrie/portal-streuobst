# Streuobstwiesen Data Processing

Dieses Verzeichnis enthält die Pipeline zur Verarbeitung von OpenStreetMap-Daten für Streuobstwiesen in Deutschland.

## Was die Pipeline macht

1. Lädt den Deutschland-Extrakt von Geofabrik herunter, falls er noch nicht vorhanden ist.
2. Extrahiert mit osmium Flächen mit `landuse=orchard` und `landuse=meadow` plus `meadow=meadow_orchard`.
3. Filtert Bäume (`natural=tree`) innerhalb der Orchard-Flächen.
4. Konvertiert die OSM-Daten mit ogr2ogr zu GeoJSON.
5. Erzeugt mit tippecanoe Vector Tiles mit den Layern `wiesen`, `streuobstwiesen` und `baeume`.
6. Schreibt die Statistiken und ruft am Ende `process_laender_stats.py` für die Bundesland-Auswertung auf.

## Ausgabe

- `output/all_streuobstwiesen.geojson`
- `output/streuobstwiesen.mbtiles`
- `output/stats.json`, `output/stats_laender.json`, `output/stats.csv`

Ist die Umgebungsvariable `PORTAL_DATA_DIR` gesetzt, landen `stats.json` und
`stats_laender.json` zusätzlich direkt dort. Auf dem Server zeigt sie auf das
Datenverzeichnis der Web-App (`/srv/portal-streuobst/data`), sodass der Cron-Lauf
ohne separaten Kopierschritt auskommt. Das Deployment setzt sie in der `.env`.

## Setup und Start

Empfohlen ist Docker:

```bash
chmod +x run_docker.sh
./run_docker.sh
```

Manuell auf Ubuntu:

```bash
sudo apt-get update
sudo apt-get install osmium-tool gdal-bin python3 python3-pip

git clone https://github.com/felt/tippecanoe.git
cd tippecanoe && make && sudo make install

python3 -m venv venv
source venv/bin/activate
pip install -r requirements.txt
python process_streuobstwiesen.py
```

### Server-Lauf per Cron

Auf dem Server startet der root-Cron `run_pipeline.sh`:

```
30 2 * * 1 /srv/data-streuobst/run_pipeline.sh >> /srv/data-streuobst/logs/cron.log 2>&1
```

Das Skript lässt die Pipeline im Vordergrund laufen und startet danach den
Tileserver der Web-App neu. tileserver-gl öffnet die MBTiles nur beim Start und
liefert sonst weiter die alte, bereits ersetzte Datei aus. Anschließend prüft
es, ob der Tileserver die neue Datei offen hat und ob nur ein Container den
Traefik-Router `wiesentileserver` bedient. Den Pfad zur Web-App
(`WEB_DEPLOY_PATH`) schreibt das Deployment in die `.env`.

Das Deployment selbst startet keinen Pipeline-Lauf, es aktualisiert nur Dateien
und Image.

### Compose

`docker-compose.yml` beschreibt den Server-Lauf und nutzt das Image aus der Registry.

Für einen lokalen Build muss `docker-compose.local.yml` explizit dazugeladen werden.
Sie heißt bewusst nicht `docker-compose.override.yml`, weil Compose diese sonst
automatisch mitlädt und der Server dadurch ein veraltetes lokales Image benutzt hätte:

```bash
docker compose -f docker-compose.yml -f docker-compose.local.yml up --build
```

## DZT Knowledge Graph – Routen herunterladen

`download_streuobst_routes.py` lädt Wander- und Radwege via SPARQL aus dem DZT Knowledge Graph und speichert sie als GeoJSON in `output/`. Voraussetzung: `DZT_API_KEY` in `.env`.

```bash
source venv/bin/activate
python download_streuobst_routes.py [--search TEXT] [--search-field name|description|keywords|publisher] [--test]
```

`--test` lädt nur 5 Treffer. Ausgabe: `{suchbegriff}_routes.geojson` und `{suchbegriff}_routes_no_geometry.geojson`.

## Historische Luftbilder – Abdeckung pro Jahr ermitteln

`build_historical_aerial_coverage.py` ermittelt, welche Gebiete der LGL-BW-WMS je Erfassungsjahr tatsächlich abdeckt. Die Capabilities der Dienste melden nur eine BBox für ganz Baden-Württemberg, obwohl pro Jahr jeweils nur ein Teil des Landes beflogen wurde. Das Skript tastet die Dienste deshalb ab: ein GetMap pro Jahr über die BW-Ausdehnung, dann wird der Alphakanal auf ein 1-km-Raster reduziert.

```bash
source venv/bin/activate
python build_historical_aerial_coverage.py [--cell-size 1000] [--out PATH]
```

Ausgabe: `web/public/data/historical-aerial-coverage.json` (lauflängenkodiertes Raster, ca. 76 KB). Die Kartenansicht lädt die Datei und blendet Jahre aus, die den aktuellen Ausschnitt nicht abdecken. Nach einer Neudigitalisierung durch das LGL (neue Jahrgänge, nachgelieferte Gebiete) das Skript erneut laufen lassen und die Datei committen.
