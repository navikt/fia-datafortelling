# Fia datafortelling
Datafortelling basert på data fra fagsystemet [Fia](https://github.com/navikt/lydia-api).
Prosjektet bygges med github [workflow](https://docs.github.com/en/actions/writing-workflows/about-workflows) og deployes til NAIS som en [NAIS job](https://docs.nais.io/workloads/job/).

## Innhold
- [Oppsett](#oppsett)
	- [Installer Quarto](#installer-quarto)
	- [Installer uv](#installer-uv)
	- [Git pre-commit hooks](#git-pre-commit-hooks)
	- [Sett opp virtuelt miljø](#sett-opp-virtuelt-miljø)
- [Kjør prosjektet](#kjør-prosjektet)
	- [Bygg og test imaget lokalt](#bygg-og-test-imaget-lokalt)
	- [Test større endringer i prod-copy](#test-større-endringer-i-prod-copy)
- [Vedlikehold og videreutvikling](#vedlikehold-og-videreutvikling)
	- [Python-tester](#python-tester)
	- [Oppdatering av avhengigheter](#oppdatering-av-avhengigheter)
- [Henvendelser](#henvendelser)
- [Krediteringer](#krediteringer)
----

# Oppsett
Dette prosjektet bruker Quarto for å generere html filer for datafortellingene.

Som prosjekt- og avhengighetsmanager bruker vi [uv](https://docs.astral.sh/uv/).

Prosjektet krever at riktig versjon av Python er installert, som definert i [pyproject.toml](pyproject.toml) og [.python-version](.python-version).

## Installer Quarto
Installer Quarto ved å følge guiden [på quarto sine nettsider](https://quarto.org/docs/get-started/).

## Installer uv
[uv](https://docs.astral.sh/uv/) kan installeres med:
```bash
curl -LsSf https://astral.sh/uv/install.sh | sh
```

evt med andre måter som forklart [på uv sine nettsider](https://docs.astral.sh/uv/getting-started/installation/#homebrew).

Om ønskelig kan uv også installere og [håndtere forskjellige Python versjoner for deg](https://docs.astral.sh/uv/guides/install-python/).

## Git pre-commit hooks
Installer git pre-commit hooks med
```bash
uv run pre-commit install
```

## Sett opp virtuelt miljø
Avhengigheter og oppsettet av prosjektet er definert i [pyproject.toml](pyproject.toml), denne og [uv.lock](uv.lock) brukes av uv for å lage det i virtuelle miljøet.

For å opprette det virtuelle miljøet og installere avhengighetene, kjør:
```bash
uv sync
```
output fra disse sier også hvor det virtuelle miljøet legges (default i en .venv mappe i roten av prosjektet), hvilken Python interpreter som ble brukt og versjonen av Python.

# Kjør prosjektet
Datafortellingene renderes og lastes opp til NADA med [main.py](main.py). Ferdig rendret filer blir lagt i mappen `pages` og lastes opp til NADA av scriptet.
1. Logg på Google Cloud CLI `nais login`
2. Sett `PROJECT` og `DATASET` til datakilden du har tilgang til, for eksempel `export PROJECT=pia-dev-214a` og `export DATASET=pia_bigquery_sink_v1_dataset_dev`. Kjør `uv run main.py` for å rendere alle datafortellingene. Uten opplastingsrettigheter avslutter lokal kjøring med feil etter rendering, men filene blir liggende i `pages`.
3. Åpne output filen i [index.html](pages/index.html) i en nettleser.

## Bygg og test imaget lokalt

Kjører du Colima på Apple Silicon, sett av 8 GiB RAM til Colima før du kjører røyktesten. Den kjører `linux/amd64` under emulering. I lokal testing gikk Pandoc tom for minne med 4 GiB, men testen bestod med 8 GiB. Dette er en anbefaling for lokal kjøring, ikke et minnekrav for Nais-jobben.

Stopp Colima hvis den kjører, og åpne konfigurasjonen med `colima start --edit`. Sett `memory: 8` og lagre. Colima bruker innstillingen også ved senere oppstarter. Å stoppe Colima stopper også containerne i profilen.

Docker trenger lesetilgang til Navs Artifact Registry når det henter Chainguard-baseimagene. Bygg for samme plattform som CI:

```bash
docker build --platform linux/amd64 -t datafortelling .
sh tests/quarto-image-smoke.sh datafortelling
```

Røyktesten rendrer en Quarto-side med en Python-celle og en Plotly-figur. Den trenger ikke BigQuery eller Google-legitimasjon, og laster ikke opp noe.

For å teste en side med data fra BigQuery trenger du tilgang til datasettet. Kjør `gcloud auth application-default login`, sett `ADC` til banen til legitimasjonsfilen og eksporter `PROJECT` og `DATASET` som beskrevet over. Overstyr imagets entrypoint med `quarto` for å rendre uten opplasting til NADA.

```bash
docker run --rm --platform linux/amd64 -e PROJECT -e DATASET \
  -e GOOGLE_APPLICATION_CREDENTIALS=/tmp/keys/adc.json \
  -v "$ADC:/tmp/keys/adc.json:ro" --entrypoint quarto \
  datafortelling render datafortelling/sak/norge.qmd
```

## Kjør kun én datafortelling
Sett `PROJECT` og `DATASET` som beskrevet over. For å rendere en individuell Quarto-fil kan du kjøre for eksempel:
```bash
source .venv/bin/activate
quarto render datafortelling/sak/norge.qmd
```

Eller ved å bruke uv for å aktivere miljøet:
```bash
uv run quarto render datafortelling/sak/norge.qmd
```

## Kjør NAIS job manuelt
Prosjektet bygges med github [workflow](https://docs.github.com/en/actions/writing-workflows/about-workflows) og deployes til NAIS som en [NAIS job](https://docs.nais.io/workloads/job/).

Jobben kjører daglige, i intervaller som er definert i cron-utrykket `spec.schedule` i [nais.yaml](.nais/nais.yaml). Når jobben spinner opp kjører den [main.py](main.py).

Velg "Trigger run" fra [NAIS console](https://console.nav.cloud.nais.io/team/pia/prod-gcp/job/fia-datafortelling) og gi gjenkjennelig navn, feks: "ad-hoc".

## Test større endringer i prod-copy

Datafortellingen har ikke et eget dev-miljø. BigQuery-datasettet i dev kan brukes lokalt, men har for lite data til å rendre hele fortellingen. En full kjøring mot dev-data kan derfor feile selv om endringen fungerer med prod-data.

Bruk `fia-datafortelling-2` (prod-copy) til å teste større endringer før merge, for eksempel bytte av baseimage eller oppgradering av et bibliotek til en ny hovedversjon. Kopien kjører i `prod-gcp` og leser samme BigQuery-datasett som `fia-datafortelling`, men publiserer til en egen Quarto-ressurs. Verdiene ligger i [.nais/prod-copy.yaml](.nais/prod-copy.yaml).

En push til branchen som er angitt i `deploy-prod-copy-branch` i [deploy-workflowen](.github/workflows/deploy.yml), bygger imaget, kjører tester og skanner imaget før workflowen deployer kopien. Skanningen stopper deploy ved fikserbare CRITICAL-funn. Kopien kjører én gang ved deploy, uten daglig tidsplan. Push til denne branchen deployer ikke den ordinære prod-jobben.

Før første push må teamet bekrefte at `fia-quarto-secrets` i Nais Console for `pia` i `prod-gcp` kan laste opp til den nye Quarto-ressursen, og at ressursen har samme lesetilgang som dagens side. Ingen tokenverdi skal ligge i Git. En ny Naisjob får egen workload-identitet; kontroller at den kan lese prod-BigQuery når Nais har provisjonert tilgangen.

Etter push, kontroller at dagens prod-jobb er hoppet over i workflowen, at `fia-datafortelling-2` har fullført med exitkode 0 i Nais Console, og at loggen viser `pages/index.html` og vellykket NADA-opplasting. Bekreft at den nye siden vises. Ved feil kan teamet stanse nye branch-deployer ved å deaktivere kopiens deploy-jobb; den opprinnelige prod-jobben og dens Quarto-ID skal ikke endres.

# Vedlikehold og videreutvikling

## Python-tester
Testene fanger opp feil før vi deployer. De sjekker at BigQuery-kilden bruker `PROJECT` og `DATASET`, og at manglende eller tomme verdier gir feil. De sjekker også at feil ved rendering eller opplasting ikke skjules. Hvis rendering feiler, skal opplasting ikke starte.

Kjør testene med `uv run pytest`. CI kjører samme kommando.

## Oppdatering av avhengigheter
1. Se etter utdaterte avhengigheter med: `uv tree --outdated --depth 1` 
2. Oppdater disse avhengighetene i [pyproject.toml](pyproject.toml) til nyeste versjon.
3. Kjør `uv sync --upgrade` for å oppdatere lock-filen og installere de nye avhengighetene, dette oppdaterer også indirekte avhengigheter. Man kan se alle med `uv tree --outdated`
4. Kjør datafortellingene for å sjekke at de fortsatt fungerer som forventet.

## Oppdatering av Python

[`.python-version`](.python-version) velger en konkret patchversjon for lokal utvikling og CI-testene. [Dockerfile](Dockerfile) bruker Chainguard-taggene `3.14-dev` og `3.14`. De kan få nye patchversjoner ved neste imagebygg. Den daglige Nais-jobben kjører imaget som allerede er bygget.

Når du bytter Python-serie, oppdaterer du [prosjektkravet](pyproject.toml), `.python-version` og begge Docker-taggene. Kjør `uv lock` og bygg og test imaget på nytt.

## Linting og formatering
Dette prosjektet bruker [ruff](https://docs.astral.sh/ruff/) som [linter](https://docs.astral.sh/ruff/linter/) og [formaterer](https://docs.astral.sh/ruff/formatter/) koden. For å kjøre ruff kan du bruke:
```bash
ruff check
```
for linting, og

```bash
ruff format
```

for å formatere koden.


# Henvendelser
Spørsmål knyttet til koden eller prosjektet kan stilles som et [issue her på GitHub](https://github.com/navikt/fia-datafortelling/issues).
## For NAV-ansatte
Interne henvendelser kan sendes via Slack i kanalen #team-pia.

# Krediteringer
## Kode generert av GitHub Copilot
Dette repoet bruker GitHub Copilot til å generere kode.
