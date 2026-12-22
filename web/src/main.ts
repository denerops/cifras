import "./style.css";
import type { Artist, CatalogEntry, CifraVersion, Playlist, SongDocument, SongRef } from "./types";
import { instruments } from "./types";
import {
  artistCatalog,
  catalog,
  countText,
  letters,
  matchingTitles,
  recentArtists,
  recentSections,
  recentSongs,
  searchSongs,
  songList,
  type Catalog,
} from "./catalog";
import { loadUser, saveUser, songPrefs, type UserState } from "./prefs";
import { appIcon, setGlyphFilled, svgIcon, type IconName } from "./icons";
import { dismissChordPopover, instrumentsIn, renderSong, songText } from "./reader";
import { capoPlayHint, fold, initialLetter, transposeChord } from "./transpose";
import { isMobileViewport, onMobileViewportChange } from "./viewport";
import { WebMetronome, clampBPM, clampBeats } from "./metronome";
import { WebTuner, centsFrom, stringFrequency } from "./tuner";

const app = document.querySelector<HTMLElement>("#app")!;
const base = import.meta.env.BASE_URL;

let data: Catalog;
let user: UserState;
let savedCounts = new Map<number, number>();
const songCache = new Map<string, SongDocument>();
const shapeIndex: Record<string, number> = {};
let page = 0;
let pageCount = 1;
let queue: { name: string; ids: string[] } | null = null;
let searchOpen = false;
let controlsOpen = false;
let helpOpen = false;
let repaintReader: (() => void) | null = null;
let autoScroll = false;
let autoTimer = 0;
let dragSongId = "";
const metronome = new WebMetronome();
metronome.onChange = syncMetronomeView;
const tuner = new WebTuner();
tuner.onChange = paintTuner;
let mobileTabsHidden = true;
let mobileArtistLetter: string | null = null;
let mobileTab = "";
let mobileWas = false;
let controlsExpanded = false;
let openSongId = "";
let tunerString: string | null = null;
let gestureOrigin: { x: number; y: number } | null = null;

void boot();

async function boot() {
  app.textContent = "Carregando a biblioteca…";
  try {
    const response = await fetch(`${base}data/index.json`);
    if (!response.ok) throw new Error(String(response.status));
    const index = await response.json();
    data = catalog(index);
    user = loadUser(index);
    metronome.setBPM(user.metronomeBPM);
    metronome.setBeats(user.metronomeBeats);
    savedCounts = new Map();
    for (const song of index.songs as SongRef[]) {
      savedCounts.set(song.artistId, (savedCounts.get(song.artistId) ?? 0) + 1);
    }
  } catch {
    app.textContent = "Biblioteca ainda não exportada. Rode python3 web/scripts/export_library.py";
    return;
  }
  renderShell();
  window.addEventListener("hashchange", draw);
  draw();
  registerServiceWorker();
}

function registerServiceWorker() {
  if (!import.meta.env.PROD || !("serviceWorker" in navigator)) return;
  let controlled = !!navigator.serviceWorker.controller;
  let reloading = false;
  const reloadOnce = () => {
    if (reloading) return;
    reloading = true;
    location.reload();
  };
  navigator.serviceWorker.addEventListener("controllerchange", () => {
    if (!controlled) {
      controlled = true;
      return;
    }
    reloadOnce();
  });
  void navigator.serviceWorker
    .register(`${base}sw.js`)
    .then((registration) => {
      const update = () => void registration.update().catch(() => {});
      update();
      document.addEventListener("visibilitychange", () => {
        if (document.visibilityState === "visible") update();
      });
    })
    .catch(() => {});
}

function renderShell() {
  app.replaceChildren();
  const shell = el("div", "shell");
  const top = el("header", "top");
  top.id = "toolbar";
  const main = el("main", "main");
  main.id = "outlet";
  const tabs = el("nav", "tabbar");
  tabs.id = "tabbar";
  tabs.setAttribute("aria-label", "Seções");
  const topEdge = el("div", "mobile-top-edge");
  topEdge.setAttribute("aria-hidden", "true");
  shell.append(top, main, tabs, topEdge);
  app.append(shell);
  mobileWas = isMobile();
  const checkMobile = () => {
    const next = isMobile();
    if (next === mobileWas) return;
    mobileWas = next;
    draw();
  };
  onMobileViewportChange(checkMobile);
  // A launch viewport that settles after the first draw may arrive without
  // any event; recheck once shortly after mounting.
  window.setTimeout(checkMobile, 400);
  shell.addEventListener("pointerdown", onMobilePointerDown);
  shell.addEventListener("pointerup", onMobilePointerUp);
  document.addEventListener("keydown", onKey);
  document.addEventListener("visibilitychange", () => {
    void syncWakeLock();
  });
  void syncWakeLock();
  document.addEventListener("click", () => closePop());
  window.addEventListener("wheel", () => {
    if (autoScroll) setAutoScroll(false);
  }, { passive: true });
}

function onKey(event: KeyboardEvent) {
  if (event.isComposing) return;
  if (searchOpen && (event.key === "ArrowDown" || event.key === "ArrowUp" || event.key === "Enter")) {
    const rows = [...document.querySelectorAll<HTMLButtonElement>(".spot-row")];
    if (!rows.length) return;
    event.preventDefault();
    const current = rows.findIndex((row) => row.getAttribute("aria-selected") === "true");
    if (event.key === "Enter") {
      rows[current >= 0 ? current : 0]?.click();
      return;
    }
    const next = event.key === "ArrowDown"
      ? Math.min(rows.length - 1, current < 0 ? 0 : current + 1)
      : Math.max(0, current < 0 ? 0 : current - 1);
    selectSpotRow(rows, next, true);
    return;
  }
  if (event.key === "Escape") {
    searchOpen = false;
    controlsOpen = false;
    helpOpen = false;
    setAutoScroll(false);
    closePop();
    draw();
    return;
  }
  if (handleCommandKey(event)) return;
  if (isTyping(event.target)) return;
  handlePlainKey(event);
}

function handleCommandKey(event: KeyboardEvent): boolean {
  if (!(event.metaKey || event.ctrlKey) || event.altKey) return false;
  if (event.key === "i" || event.key === "I") {
    event.preventDefault();
    searchOpen = false;
    helpOpen = false;
    controlsOpen = false;
    navigate("");
    return true;
  }
  if (event.key === "=" || event.key === "+") {
    event.preventDefault();
    bumpFont(1);
    return true;
  }
  if (event.key === "-") {
    event.preventDefault();
    bumpFont(-1);
    return true;
  }
  return false;
}

function handlePlainKey(event: KeyboardEvent) {
  if (event.metaKey || event.ctrlKey) return;
  if (event.altKey && event.code === "Space") {
    event.preventDefault();
    searchOpen = true;
    helpOpen = false;
    draw();
    return;
  }
  if (event.altKey) return;

  if (event.key === "Tab") {
    event.preventDefault();
    if (!event.repeat) toggleTablature();
    return;
  }
  if (event.key === "h" || event.key === "H") {
    if (event.repeat) return;
    event.preventDefault();
    helpOpen = !helpOpen;
    if (helpOpen) searchOpen = false;
    draw();
    return;
  }
  if (event.key === "m" || event.key === "M") {
    if (event.repeat || !readingSong()) return;
    event.preventDefault();
    controlsOpen = !controlsOpen;
    repaintReader?.();
    return;
  }
  if (event.key === "s" || event.key === "S") {
    if (event.repeat || !readingSong() || (!isMobile() && user.scrollMode !== "continuous")) return;
    event.preventDefault();
    setAutoScroll(!autoScroll);
    return;
  }
  if (event.key === "+" || event.key === "=") {
    if (!readingSong()) return;
    event.preventDefault();
    transposeBy(1);
    return;
  }
  if (event.shiftKey) return;
  if (event.key === "-") {
    if (!readingSong()) return;
    event.preventDefault();
    transposeBy(-1);
    return;
  }
  if (event.key === "0") {
    if (event.repeat || !readingSong()) return;
    event.preventDefault();
    resetTranspose();
    return;
  }
  if (event.key === "1" || event.key === "2" || event.key === "3") {
    if (isMobile()) return;
    event.preventDefault();
    setColumns(Number(event.key));
    return;
  }
  if (!readingSong() || isMobile() || user.scrollMode !== "pages") return;
  if (event.key === "ArrowUp" || event.key === "PageUp") {
    event.preventDefault();
    page = Math.max(0, page - 1);
    repaintReader?.();
  } else if (event.key === "ArrowDown" || event.key === "PageDown") {
    event.preventDefault();
    page = Math.min(pageCount - 1, page + 1);
    repaintReader?.();
  }
}

function isTyping(target: EventTarget | null): boolean {
  if (target instanceof HTMLTextAreaElement) return true;
  if (target instanceof HTMLInputElement) {
    return target.type !== "checkbox" && target.type !== "radio" && target.type !== "range" && target.type !== "button";
  }
  return target instanceof HTMLElement && target.isContentEditable;
}

function readingSong(): boolean {
  return location.hash.startsWith("#/song/");
}

function currentSong(): SongDocument | null {
  if (!readingSong()) return null;
  const id = decodeURIComponent(location.hash.replace(/^#\/?song\//, ""));
  const ref = data.songsById.get(id);
  return ref ? songCache.get(ref.file) ?? null : null;
}

function bumpFont(delta: number) {
  const next = Math.max(11, Math.min(28, user.fontSize + delta));
  if (next === user.fontSize) return;
  user.fontSize = next;
  saveUser(user);
  if (!readingSong()) return;
  page = 0;
  repaintReader?.();
}

function setColumns(count: number) {
  const next = Math.max(1, Math.min(3, count));
  if (user.columnCount === next) return;
  user.columnCount = next;
  saveUser(user);
  if (!readingSong() || user.scrollMode !== "pages") return;
  page = 0;
  repaintReader?.();
}

function transposeBy(delta: number) {
  const song = currentSong();
  if (!song || !repaintReader) return;
  shift(song, delta, repaintReader);
}

function resetTranspose() {
  const song = currentSong();
  if (!song || !repaintReader) return;
  const next = songPrefs(user, song.id);
  if (next.transpose === 0) return;
  next.transpose = 0;
  user.prefs[song.id] = next;
  saveUser(user);
  repaintReader();
}

function toggleTablature() {
  const song = currentSong();
  const prefs = song ? songPrefs(user, song.id) : null;
  const hidden = user.hideTablature || Boolean(prefs?.hideTablature);
  user.hideTablature = !hidden;
  if (song && prefs) {
    prefs.hideTablature = !hidden;
    user.prefs[song.id] = prefs;
  }
  saveUser(user);
  repaintReader?.();
}

function draw() {
  const outlet = document.querySelector<HTMLElement>("#outlet");
  if (!outlet) return;
  dismissChordPopover();
  closePop();
  const route = location.hash.replace(/^#\/?/, "");
  if (!route.startsWith("song/")) {
    repaintReader = null;
    setAutoScroll(false);
    if (route !== "metronome") metronome.stop();
  }
  if (route !== "tuner") tuner.stop();
  document.querySelector(".shell")?.classList.toggle("mobile", isMobile());
  const artist = route.startsWith("artist/");
  const reading = route.startsWith("song/");
  outlet.classList.toggle("reader-main", reading);
  outlet.classList.toggle("artist-page", artist);
  document.querySelector(".shell")?.classList.toggle("artist", artist);
  document.querySelector(".shell")?.classList.toggle("reader", reading);
  const songRoute = reading ? decodeURIComponent(route.replace(/^song\//, "")) : "";
  if (songRoute !== openSongId) {
    openSongId = songRoute;
    if (reading && isMobile()) {
      mobileTabsHidden = true;
      controlsOpen = false;
      controlsExpanded = false;
    }
  }
  if (isMobile()) updateMobileChrome(route);
  else updateToolbar(route);
  window.scrollTo(0, 0);
  outlet.replaceChildren();
  const [head, ...rest] = route.split("/");
  const id = decodeURIComponent(rest.join("/"));
  const mobileOnly = head === "artists" || head === "search" || head === "settings" || head === "metronome" || head === "tuner";
  if (!head || (mobileOnly && !isMobile())) drawHome(outlet);
  else if (head === "recents") drawCollection(outlet, "Recentes", recentSongs(data, user), true);
  else if (head === "favorites") drawCollection(outlet, "Favoritos", songList(data, user.favorites), false);
  else if (head === "artist") drawArtist(outlet, Number(id));
  else if (head === "playlist") drawPlaylist(outlet, Number(id));
  else if (head === "artists") drawArtists(outlet);
  else if (head === "search") drawSearch(outlet);
  else if (head === "settings") drawSettings(outlet);
  else if (head === "metronome") drawMetronomePage(outlet);
  else if (head === "tuner") drawTuner(outlet);
  else if (head === "song") {
    drawReader(outlet, id).catch((error: unknown) => {
      outlet.replaceChildren(p(error instanceof Error ? error.message : "Não foi possível abrir a cifra."));
    });
  } else drawHome(outlet);
  const nested = head === "recents" || head === "favorites" || head === "artist" || head === "playlist";
  if (isMobile() && nested) outlet.prepend(mobileBack());
}

function updateToolbar(route: string) {
  const toolbar = document.querySelector<HTMLElement>("#toolbar");
  if (!toolbar) return;
  const reading = route.startsWith("song/");
  const nested = route.length > 0;
  toolbar.replaceChildren();
  const leading = el("div", "toolbar-side");
  if (nested) {
    leading.append(iconButton("back", "Voltar", () => history.back()));
    leading.append(iconButton("house", "Página inicial", () => navigate("")));
  }
  if (reading) {
    leading.append(iconButton("sliders", "Controles da cifra", () => {
      controlsOpen = !controlsOpen;
      repaintReader?.();
    }, controlsOpen));
  }
  const center = el("div", "window-title");
  if (reading) {
    const song = data.songsById.get(decodeURIComponent(route.slice("song/".length)));
    if (song) {
    const artist = document.createElement("button");
    artist.type = "button";
    artist.textContent = song.artist;
    artist.addEventListener("click", () => navigate(`artist/${song.artistId}`));
    const dot = el("span", "dot");
    dot.textContent = "·";
    const title = document.createElement("strong");
    title.textContent = song.title;
    center.append(artist, dot, title);
    }
  }
  const trailing = el("div", "toolbar-side end");
  trailing.append(iconButton("search", "Buscar", () => {
    searchOpen = !searchOpen;
    if (searchOpen) helpOpen = false;
    draw();
  }, searchOpen));
  trailing.append(iconButton("help", "Ajuda", () => {
    helpOpen = !helpOpen;
    if (helpOpen) searchOpen = false;
    draw();
  }, helpOpen));
  toolbar.append(leading, center, trailing);
  document.querySelector(".spotlight-scrim")?.remove();
  document.querySelector(".help-scrim")?.remove();
  if (searchOpen) toolbar.after(spotlight());
  if (helpOpen) toolbar.after(helpSheet());
}

function helpSheet(): HTMLElement {
  const scrim = el("div", "help-scrim");
  scrim.addEventListener("click", (event) => {
    if (event.target === scrim) {
      helpOpen = false;
      draw();
    }
  });
  const sheet = el("div", "help-sheet");
  const head = el("div", "help-head");
  const text = el("div", "grow");
  const title = document.createElement("h2");
  title.textContent = "Ajuda";
  const subtitle = p("Cifras — leitor de cifras, com a biblioteca salva neste navegador.");
  text.append(title, subtitle);
  const close = document.createElement("button");
  close.type = "button";
  close.textContent = "Fechar";
  close.addEventListener("click", () => {
    helpOpen = false;
    draw();
  });
  head.append(text, close);
  const columns = el("div", "help-columns");
  const leading = el("div", "help-stack");
  leading.append(
    helpColumn("Abrir e navegar", [
      ["⌥Space", "Buscar músicas e artistas"],
      ["⌘I", "Ir para a página inicial"],
      ["M", "Abrir ou fechar os controles"],
      ["H", "Abrir esta ajuda"],
      ["Esc", "Fechar busca, controles e ajuda"],
    ]),
    helpColumn("Como usar", [
      ["1.", "Busque na Biblioteca pela lupa da barra ou com ⌥Space."],
      ["2.", "Com a cifra aberta, Controles abre o painel à esquerda: Ensaio (tom e instrumento) e Leitura."],
      ["3.", "O tom é lembrado por cifra. Instrumento, colunas, fonte e modos de exibição valem para todas."],
      ["4.", "Os diagramas ficam à esquerda, na ordem da música. Estudo e Palco ajustam a leitura."],
      ["5.", "Navegue por páginas (↑ ↓) ou ative o modo Scroll."],
      ["6.", "Favoritar e playlist ficam no menu ⋯ dos controles."],
      ["7.", "Abra uma playlist para ir à música anterior ou à próxima."],
    ]),
  );
  columns.append(leading, helpColumn("Leitura da cifra", [
    ["↑ ↓", "Mudar de página"],
    ["S", "Play / pause do auto-scroll (modo Scroll)"],
    ["1 / 2 / 3", "Usar 1, 2 ou 3 colunas"],
    ["+ / −", "Subir ou descer o tom"],
    ["0", "Voltar ao tom original"],
    ["⌘+ / ⌘−", "Aumentar ou diminuir o texto"],
    ["Tab", "Ocultar ou mostrar tablaturas"],
  ]));
  sheet.append(head, columns);
  scrim.append(sheet);
  return scrim;
}

function helpColumn(title: string, rows: [string, string][]): HTMLElement {
  const column = el("div", "help-section");
  const heading = document.createElement("h3");
  heading.textContent = title;
  const list = el("div", "help-list");
  for (const [key, label] of rows) {
    const row = el("div", "help-row");
    const k = el("span", "help-key");
    k.textContent = key;
    const text = el("span");
    text.textContent = label;
    row.append(k, text);
    list.append(row);
  }
  column.append(heading, list);
  return column;
}

function spotlight(): HTMLElement {
  const scrim = el("div", "spotlight-scrim");
  scrim.addEventListener("click", (event) => {
    if (event.target === scrim) {
      searchOpen = false;
      draw();
    }
  });
  const panel = el("div", "spotlight");
  const field = el("div", "spotlight-field");
  field.append(svgIcon("search"));
  const input = document.createElement("input");
  input.type = "search";
  input.placeholder = "Buscar músicas e artistas";
  input.setAttribute("aria-label", "Buscar");
  const clear = iconButton("clear", "Limpar busca", () => {
    input.value = "";
    clear.hidden = true;
    fillSpotlight(hits, "");
    input.focus();
  });
  clear.hidden = true;
  const hits = el("div", "spotlight-hits");
  hits.hidden = true;
  input.addEventListener("input", () => {
    clear.hidden = !input.value;
    fillSpotlight(hits, input.value);
  });
  field.append(input, clear);
  panel.append(field, hits);
  scrim.append(panel);
  queueMicrotask(() => input.focus());
  return scrim;
}

function fillSpotlight(hits: HTMLElement, query: string) {
  hits.replaceChildren();
  const folded = fold(query);
  if (!folded) {
    hits.hidden = true;
    return;
  }
  hits.hidden = false;
  hits.classList.remove("empty");
  const songs = searchSongs(data, query);
  const artists = data.index.artists.filter((artist) => fold(artist.name).includes(folded)).slice(0, 6);
  if (!songs.length && !artists.length) {
    hits.classList.add("empty");
    const empty = el("p", "spotlight-empty");
    empty.textContent = `Nenhum resultado para “${query.trim()}”`;
    hits.append(empty);
    return;
  }
  if (artists.length) {
    hits.append(spotLabel("Artistas"));
    for (const artist of artists) {
      const row = spotRow(artist.name, countText(Math.max(savedCounts.get(artist.id) ?? 0, artist.catalogCount ?? 0)), null, () => {
        searchOpen = false;
        navigate(`artist/${artist.id}`);
      });
      row.insertBefore(avatar(artist.name, artist.imageURL, false), row.firstChild);
      hits.append(row);
    }
  }
  if (songs.length) {
    hits.append(spotLabel("Biblioteca"));
    for (const song of songs) {
      hits.append(spotRow(song.title, song.artist, "note", () => {
        searchOpen = false;
        openSong(song.id);
      }));
    }
  }
  const rows = [...hits.querySelectorAll<HTMLButtonElement>(".spot-row")];
  if (rows.length) selectSpotRow(rows, 0);
}

function selectSpotRow(rows: HTMLButtonElement[], index: number, scroll = false) {
  rows.forEach((row, position) => {
    if (position === index) row.setAttribute("aria-selected", "true");
    else row.removeAttribute("aria-selected");
  });
  if (scroll) rows[index]?.scrollIntoView({ block: "nearest" });
}

function spotLabel(title: string): HTMLElement {
  const label = el("p", "spot-label");
  label.textContent = title;
  return label;
}

function spotRow(title: string, subtitle: string, icon: IconName | null, onClick: () => void): HTMLButtonElement {
  const row = document.createElement("button");
  row.type = "button";
  row.className = "spot-row";
  if (icon) {
    const mark = el("span", "spot-icon");
    mark.append(svgIcon(icon));
    row.append(mark);
  }
  const text = el("span", "grow");
  const name = document.createElement("strong");
  name.textContent = title;
  const detail = el("span", "muted");
  detail.textContent = subtitle;
  text.append(name, detail);
  row.append(text);
  row.addEventListener("click", onClick);
  row.addEventListener("pointerenter", () => {
    const rows = [...document.querySelectorAll<HTMLButtonElement>(".spot-row")];
    selectSpotRow(rows, rows.indexOf(row));
  });
  return row;
}

function drawHome(outlet: HTMLElement) {
  const recents = recentSongs(data, user);
  const favorites = songList(data, user.favorites).slice(0, isMobile() ? 4 : 6);
  const artists = recentArtists(data, user).slice(0, 9);
  const title = document.createElement("h1");
  title.className = "library-title";
  title.textContent = "Biblioteca";
  const stack = el("div", "stack");
  if (isMobile()) {
    const head = el("div", "mobile-head");
    head.append(title, glassButton("search", "Buscar", () => navigate("search")));
    stack.append(head);
  } else {
    stack.append(title);
  }
  if (!recents.length && !favorites.length && !data.index.artists.length) {
    stack.append(p("Nenhuma cifra salva ainda."));
    stack.append(playlistSection());
    outlet.append(stack);
    return;
  }
  if (recents[0]) stack.append(continueCard(recents[0]));
  if (favorites.length) {
    const block = el("div", "home-block");
    block.append(chevronHeader("Favoritos", "favorites"));
    const grid = el("div", "fav-grid");
    for (const song of favorites) grid.append(favoriteCard(song));
    block.append(grid);
    stack.append(block);
  }
  const recentSection = el("div", "home-section");
  recentSection.append(chevronHeader("Recentes", "recents"), songListRows(recents.slice(0, 9), (song) => openSong(song.id)));
  const artistSection = el("div", "home-section");
  artistSection.append(artistHeader(null), artistRows(artists));
  stack.append(recentSection, artistSection, playlistSection());
  outlet.append(stack);
}

function playlistSection(): HTMLElement {
  const wrap = el("div");
  const heading = document.createElement("h2");
  heading.textContent = "Playlists";
  const header = el("div", "section-title");
  header.append(heading);
  wrap.append(header);
  if (!user.playlists.length) {
    const row = el("div", "empty-playlists");
    row.append(createPlaylistChip(), p("Organize cifras para o show"));
    wrap.append(row);
    return wrap;
  }
  const grid = el("div", "playlist-grid");
  for (const playlist of user.playlists) grid.append(playlistChip(playlist));
  grid.append(createPlaylistChip());
  wrap.append(grid);
  return wrap;
}

function playlistChip(playlist: Playlist): HTMLButtonElement {
  const chip = document.createElement("button");
  chip.type = "button";
  chip.className = "playlist-chip";
  const icon = el("span", "playlist-icon");
  icon.append(svgIcon("list"));
  const text = el("span", "grow");
  const name = document.createElement("strong");
  name.textContent = playlist.name;
  const count = el("span", "muted");
  count.textContent = countText(playlist.songIds.length);
  text.append(name, count);
  chip.append(icon, text);
  chip.addEventListener("click", () => navigate(`playlist/${playlist.id}`));
  return chip;
}

function createPlaylistChip(): HTMLButtonElement {
  const chip = document.createElement("button");
  chip.type = "button";
  chip.className = "playlist-chip create";
  const icon = el("span", "playlist-icon plain");
  icon.append(svgIcon("plus"));
  const text = document.createElement("strong");
  text.textContent = "Nova playlist";
  chip.append(icon, text, dashedChipFrame());
  chip.addEventListener("click", () => {
    promptDialog("Nova playlist", "Dê um nome para organizar as cifras.", "", "Criar", (name) => {
      createPlaylist(name);
    });
  });
  return chip;
}

function dashedChipFrame(): SVGSVGElement {
  const svg = document.createElementNS("http://www.w3.org/2000/svg", "svg");
  svg.setAttribute("class", "chip-dash");
  svg.setAttribute("aria-hidden", "true");
  const rect = document.createElementNS("http://www.w3.org/2000/svg", "rect");
  rect.setAttribute("x", "0.5");
  rect.setAttribute("y", "0.5");
  rect.setAttribute("width", "calc(100% - 1px)");
  rect.setAttribute("height", "calc(100% - 1px)");
  rect.setAttribute("rx", "12");
  rect.setAttribute("fill", "none");
  rect.setAttribute("stroke", "rgba(255,255,255,0.14)");
  rect.setAttribute("stroke-width", "1");
  rect.setAttribute("stroke-dasharray", "5 4");
  svg.append(rect);
  return svg;
}

function favoriteCard(song: SongRef): HTMLButtonElement {
  const node = songButton(song);
  node.className = "card";
  const mark = el("span", "heart-mark");
  mark.append(appIcon("heart", true));
  node.append(mark);
  return node;
}

function drawCollection(outlet: HTMLElement, title: string, songs: SongRef[], grouped: boolean) {
  const stack = el("div", "stack narrow collection-page");
  let query = "";
  let filter: string | null = null;
  let searching = false;
  const names = letters(songs.map((song) => song.title));
  const head = el("div", "page-head");
  const listHost = el("div");
  const searchHost = el("div");
  const barHost = el("div");
  stack.append(head);
  if (!grouped && songs.length) stack.append(barHost);
  stack.append(searchHost, listHost);
  outlet.append(stack);

  const paint = () => {
    head.replaceChildren();
    const text = el("div", "grow");
    const heading = document.createElement("h1");
    heading.textContent = title;
    text.append(heading, p(countText(songs.length)));
    head.append(text);
    if (songs.length) {
      head.append(glassButton(searching ? "close" : "search", searching ? "Fechar busca" : "Buscar nesta lista", () => {
        searching = !searching;
        if (!searching) query = "";
        paint();
        if (searching) searchHost.querySelector("input")?.focus();
      }));
    }
    if (!grouped) {
      barHost.replaceChildren(letterBar(names, query ? "" : filter, (letter) => {
        filter = letter;
        query = "";
        searching = false;
        paint();
      }, "Recentes", true));
    }
    searchHost.replaceChildren();
    if (searching) searchHost.append(listSearch(query, (value) => {
      query = value;
      syncLetters();
      paintList();
    }));
    paintList();
  };

  const syncLetters = () => {
    if (grouped) return;
    const active = fold(query) ? "" : (filter ?? "Recentes");
    for (const node of barHost.querySelectorAll("button")) {
      node.setAttribute("aria-pressed", node.textContent === active ? "true" : "false");
    }
  };

  const paintList = () => {
    listHost.replaceChildren();
    if (!songs.length) {
      listHost.append(unavailable(
        grouped ? "clock" : "heart",
        "Nenhuma música",
        grouped
          ? "Abra uma cifra para ela aparecer aqui."
          : "Marque uma cifra com o coração para ela aparecer aqui.",
        "tall",
      ));
      return;
    }
    const pool = filter && !query ? songs.filter((song) => initialLetter(song.title) === filter) : songs;
    const folded = fold(query);
    const shown = folded
      ? pool.filter((song) => fold(song.title).includes(folded) || fold(song.artist).includes(folded))
      : pool;
    if (!shown.length) {
      listHost.append(unavailable("search", "Nenhum resultado", "Nenhuma música corresponde à busca.", "mid"));
      return;
    }
    if (grouped && !query && !filter) {
      for (const group of recentSections(shown, user)) {
        const label = el("div", "group-label");
        label.textContent = group.title;
        listHost.append(label, songListRows(group.songs, (song) => openSong(song.id)));
      }
      return;
    }
    listHost.append(songListRows(shown, (song) => openSong(song.id)));
  };
  paint();
}

function drawArtist(outlet: HTMLElement, artistId: number) {
  const artist = data.artistsById.get(artistId);
  if (!artist) {
    outlet.append(p("Artista não encontrado."));
    return;
  }
  const entries = artistCatalog(data, artistId);
  if (artist.imageURL) {
    const backdrop = el("div", "artist-backdrop");
    backdrop.style.backgroundImage = `url("${artist.imageURL.replace(/"/g, "")}")`;
    outlet.append(backdrop);
  }
  const stack = el("div", "stack narrow");
  let mode: string | null = null;
  let query = "";
  let searching = false;
  let notice = "";
  const names = letters(entries.map((entry) => entry.title));
  const head = el("div", "page-head hero");
  head.append(avatar(artist.name, artist.imageURL, true));
  const text = el("div", "grow");
  const heading = document.createElement("h1");
  heading.textContent = artist.name;
  text.append(heading, p(artistCountLine(artist)));
  head.append(text);
  const filters = el("div", "filter-row");
  const searchHost = el("div");
  const noticeHost = el("div");
  const listHost = el("div");
  stack.append(head);
  if (entries.length) stack.append(filters, searchHost, noticeHost, listHost);
  else stack.append(unavailable("note", "Sem músicas", "Este artista ainda não tem cifras na biblioteca.", "tall"));
  outlet.append(stack);

  const paint = () => {
    filters.replaceChildren();
    filters.append(letterBar(names, query ? mode : mode, (letter) => {
      mode = letter;
      query = "";
      searching = false;
      paint();
    }, "Mais exibidas", true));
    filters.append(glassButton(searching ? "close" : "search", searching ? "Fechar busca" : "Buscar nesta lista", () => {
      searching = !searching;
      if (!searching) query = "";
      paint();
      if (searching) searchHost.querySelector("input")?.focus();
    }));
    searchHost.replaceChildren();
    if (searching) searchHost.append(listSearch(query, (value) => {
      query = value;
      paintList();
    }));
    noticeHost.replaceChildren(notice ? p(notice) : document.createTextNode(""));
    paintList();
  };

  const paintList = () => {
    const visible = visibleEntries(entries, mode, query);
    listHost.replaceChildren();
    if (!visible.length) {
      listHost.append(unavailable("search", "Nenhum resultado", "Nenhuma música corresponde ao filtro atual.", "mid"));
      return;
    }
    const rows = el("div", "rows");
    for (const entry of visible) {
      const song = entry.songId ? data.songsById.get(entry.songId) : undefined;
      rows.append(libraryRow({
        title: entry.title,
        subtitle: song ? playingCaption(song) : "",
        version: entry.version ?? "cifra",
        songId: entry.songId,
        compact: true,
        open: () => {
          if (entry.songId) openSong(entry.songId);
          else {
            notice = "Esta cifra ainda não está salva na biblioteca.";
            paint();
          }
        },
      }));
    }
    listHost.append(rows);
  };
  if (entries.length) paint();
}

function visibleEntries(entries: CatalogEntry[], mode: string | null, query: string): CatalogEntry[] {
  const found = matchingTitles(entries, query);
  if (fold(query)) return found;
  if (mode) return found.filter((entry) => initialLetter(entry.title) === mode);
  const featured = found
    .filter((entry) => entry.featuredRank != null)
    .sort((a, b) => (a.featuredRank ?? 0) - (b.featuredRank ?? 0));
  return featured.length ? featured : found;
}

function drawPlaylist(outlet: HTMLElement, playlistId: number) {
  const playlist = user.playlists.find((item) => item.id === playlistId);
  if (!playlist) {
    outlet.append(p("Playlist não encontrada."));
    return;
  }
  const songs = songList(data, playlist.songIds);
  const stack = el("div", "stack narrow playlist-page");
  const head = el("div", "page-head titles");
  const text = el("div", "grow");
  const heading = document.createElement("h1");
  heading.textContent = playlist.name;
  text.append(heading, p(songs.length === 1 ? "1 música" : `${songs.length} músicas`));
  head.append(text, iconButton("more", "Opções da playlist", (event) => {
    event.stopPropagation();
    openMenu(event.currentTarget as HTMLElement, [
      ["Renomear", () => promptDialog("Renomear playlist", "", playlist.name, "Salvar", (name) => {
        playlist.name = name;
        saveUser(user);
        draw();
      }), "pencil"],
      ["Excluir playlist", () => confirmDialog("Excluir playlist?", "As cifras continuam salvas na biblioteca.", () => {
        user.playlists = user.playlists.filter((item) => item.id !== playlist.id);
        saveUser(user);
        navigate("");
      }), "trash"],
    ], false);
  }));
  stack.append(head);
  if (!songs.length) {
    const empty = el("div", "empty-state");
    const mark = svgIcon("list");
    mark.classList.add("empty-mark");
    const title = document.createElement("strong");
    title.textContent = "Playlist vazia";
    empty.append(mark, title, p("Abra uma cifra e use o ícone de bookmark para adicionar músicas aqui."));
    stack.append(empty);
  } else {
    const rows = el("div", "rows");
    for (const song of songs) {
      rows.append(libraryRow({
        title: song.title,
        subtitle: song.artist,
        cover: artistOf(song),
        open: () => openSong(song.id, { name: playlist.name, ids: playlist.songIds }),
        draggable: true,
        dragId: song.id,
        onDrop: (sourceId) => reorderPlaylist(playlist, sourceId, song.id),
        remove: () => {
          playlist.songIds = playlist.songIds.filter((id) => id !== song.id);
          saveUser(user);
          draw();
        },
      }));
    }
    stack.append(rows);
  }
  outlet.append(stack);
}

async function drawReader(outlet: HTMLElement, songId: string) {
  const ref = data.songsById.get(songId);
  if (!ref) {
    outlet.append(p("Música não encontrada."));
    return;
  }
  outlet.append(p("Abrindo cifra…"));
  const song = await loadSong(ref);
  const songRef = ref;
  if (decodeURIComponent(location.hash.replace(/^#\/?song\//, "")) !== songId) return;
  user.accessedAt[songId] = Date.now() / 1000;
  saveUser(user);
  repaintReader = paint;
  paint();

  function paint() {
    if (!outlet.isConnected) return;
    const lyricTop = document.querySelector<HTMLElement>(".sheet-scroll")?.scrollTop ?? 0;
    const railTop = document.querySelector<HTMLElement>(".rail")?.scrollTop ?? 0;
    const formTop = document.querySelector<HTMLElement>(".ios-form")?.scrollTop ?? 0;
    outlet.replaceChildren();
    const prefs = songPrefs(user, song.id);
    const body = el("div", "reader-body");
    const viewUser = isMobile() ? { ...user, scrollMode: "continuous" as const, columnCount: 1 } : user;
    pageCount = renderSong(body, song, {
      user: viewUser,
      shapeIndex,
      page,
      header: isMobile() ? readerTitle(song, songRef) : undefined,
      onShape: (name, delta) => {
        shapeIndex[name] = (shapeIndex[name] ?? 0) + delta;
      },
    });
    page = Math.min(page, Math.max(0, pageCount - 1));
    outlet.append(body);
    if (viewUser.scrollMode === "pages") outlet.append(pageChrome());
    if (isMobile()) {
      outlet.append(readerFab(), readerOverlays());
      body.addEventListener("click", (event) => {
        const target = event.target as HTMLElement;
        if (target.closest(".chord, .diagram, button, a, .reader-fab, .inspector, .ios-sheet, .performance, .reader-overlays")) return;
        mobileTabsHidden = !mobileTabsHidden;
        updateMobileChrome(location.hash.replace(/^#\/?/, ""));
      });
      body.querySelector(".sheet-scroll")?.addEventListener("pointerdown", () => {
        if (autoScroll) setAutoScroll(false);
      }, { passive: true });
    }
    if (controlsOpen) outlet.append(inspector(song, prefs, paint));
    const index = queue?.ids.indexOf(song.id) ?? -1;
    if (queue && index >= 0 && queue.ids.length > 1) outlet.append(performanceBar(index));
    if (isMobile()) {
      requestAnimationFrame(() => {
        const sheet = document.querySelector<HTMLElement>(".sheet-scroll");
        const rail = document.querySelector<HTMLElement>(".rail");
        const form = document.querySelector<HTMLElement>(".ios-form");
        if (sheet) sheet.scrollTop = lyricTop;
        if (rail) rail.scrollTop = railTop;
        if (form) form.scrollTop = formTop;
      });
    }
  }

  function pageChrome(): HTMLElement {
    const pager = el("div", "page-chrome");
    const up = iconButton("up", "Página anterior", () => {
      page = Math.max(0, page - 1);
      paint();
    });
    const down = iconButton("down", "Próxima página", () => {
      page = Math.min(pageCount - 1, page + 1);
      paint();
    });
    up.disabled = page <= 0;
    down.disabled = page + 1 >= pageCount;
    const total = el("span");
    total.textContent = String(pageCount);
    pager.append(up, bold(String(page + 1)), total, down);
    return pager;
  }

  function performanceBar(index: number): HTMLElement {
    const bar = el("div", "performance");
    const back = iconButton("backward", "Música anterior", () => stepPerformance(-1));
    const forward = iconButton("forward", "Próxima música", () => stepPerformance(1));
    back.disabled = index <= 0;
    forward.disabled = !queue || index >= queue.ids.length - 1;
    const label = el("div");
    const count = document.createElement("b");
    count.textContent = `${index + 1} de ${queue?.ids.length ?? 0}`;
    label.append(count);
    if (queue?.name) label.append(p(queue.name));
    bar.append(back, label, forward);
    return bar;
  }
}

function inspector(song: SongDocument, prefs: ReturnType<typeof songPrefs>, paint: () => void): HTMLElement {
  if (isMobile()) return mobileControls(song, prefs, paint);
  const scrim = el("div", "inspector-scrim");
  scrim.addEventListener("click", (event) => {
    if (event.target === scrim) {
      controlsOpen = false;
      paint();
    }
  });
  const panel = el("aside", "inspector");
  panel.addEventListener("click", (event) => event.stopPropagation());
  const scroller = el("div", "inspector-scroll");
  scroller.append(
    ensaio(song, prefs, paint),
    zoneRule(),
    tempo(paint),
    zoneRule(),
    leitura(song, prefs, paint),
    zoneRule(),
    readerFooter(song, paint),
  );
  panel.append(inspectorHead(song, paint), scroller);
  scrim.append(panel);
  return scrim;
}

function mobileControls(song: SongDocument, prefs: ReturnType<typeof songPrefs>, paint: () => void): HTMLElement {
  const scrim = el("div", "ios-sheet-scrim");
  scrim.addEventListener("click", (event) => {
    if (event.target === scrim) closeMobileControls(paint);
  });
  const sheet = el("aside", "ios-sheet");
  if (controlsExpanded) sheet.classList.add("expanded");
  sheet.addEventListener("click", (event) => event.stopPropagation());

  const grabber = document.createElement("button");
  grabber.type = "button";
  grabber.className = "ios-grabber";
  grabber.setAttribute("aria-label", controlsExpanded ? "Reduzir controles" : "Expandir controles");
  grabber.addEventListener("click", () => {
    controlsExpanded = !controlsExpanded;
    sheet.classList.toggle("expanded", controlsExpanded);
  });

  const bar = el("div", "ios-sheet-bar");
  const title = document.createElement("strong");
  title.textContent = "Controles";
  const ok = document.createElement("button");
  ok.type = "button";
  ok.className = "ios-ok";
  ok.textContent = "OK";
  ok.addEventListener("click", () => closeMobileControls(paint));
  bar.append(el("span", "ios-sheet-side"), title, ok);

  const form = el("div", "ios-form");
  form.append(
    iosSection("Ensaio", ensaioRows(song, prefs, paint)),
    iosSection("Tempo", tempoRows(paint)),
    iosSection("Leitura", leituraRows(song.id, prefs, paint)),
    iosSection("Presets", presetRows(song, paint)),
    iosSection("Música", musicRows(song, paint)),
    awakeSection(paint),
    iosSection("", [iosLink("Afinador", "tuner", () => {
      closeMobileControls(paint);
      window.setTimeout(() => navigate("tuner"), 280);
    })]),
  );
  sheet.append(grabber, bar, form);
  bindControlsSheetDrag(sheet, form, paint);
  scrim.append(sheet);
  return scrim;
}

function bindControlsSheetDrag(
  sheet: HTMLElement,
  form: HTMLElement,
  paint: () => void,
) {
  let pointerId = -1;
  let startY = 0;
  let startHeight = 0;
  let startScroll = 0;
  let dragging = false;
  let suppressClick = false;
  let mode: "none" | "sheet" | "scroll" = "none";

  const mediumHeight = () => Math.min(window.innerHeight * 0.52, 520);
  const largeHeight = () => Math.min(window.innerHeight * 0.92, 860);

  const capture = (id: number) => {
    try {
      if (!sheet.hasPointerCapture(id)) sheet.setPointerCapture(id);
    } catch {
      // Pointer capture needs an active pointer; keep dragging without it.
    }
  };

  const ownsSheet = (dy: number) => {
    if (mode === "sheet" || dragging) return true;
    const expanded = sheet.classList.contains("expanded");
    const atTop = form.scrollTop <= 0;
    if (!expanded) return true;
    return atTop && dy > 0;
  };

  const beginSheetDrag = (clientY: number) => {
    dragging = true;
    mode = "sheet";
    sheet.classList.add("dragging");
    const dy = clientY - startY;
    const next = Math.min(largeHeight(), Math.max(96, startHeight - dy));
    sheet.style.height = `${next}px`;
    form.scrollTop = startScroll;
  };

  sheet.addEventListener("pointerdown", (event) => {
    if (event.pointerType === "mouse" && event.button !== 0) return;
    const target = event.target as HTMLElement;
    if (target.closest(".ios-ok, input, textarea, .track")) {
      pointerId = -1;
      mode = "none";
      dragging = false;
      return;
    }
    pointerId = event.pointerId;
    startY = event.clientY;
    startHeight = sheet.getBoundingClientRect().height;
    startScroll = form.scrollTop;
    dragging = false;
    suppressClick = false;
    mode = target.closest(".ios-grabber, .ios-sheet-bar") ? "sheet" : "scroll";
  });

  sheet.addEventListener("pointermove", (event) => {
    if (event.pointerId !== pointerId || mode === "none") return;
    const dy = event.clientY - startY;
    if (!dragging && Math.abs(dy) < 8) return;
    if (!ownsSheet(dy)) return;
    beginSheetDrag(event.clientY);
    capture(event.pointerId);
    event.preventDefault();
  }, { passive: false });

  sheet.addEventListener("touchmove", (event) => {
    if (mode === "none" || event.touches.length !== 1) return;
    const target = event.target as HTMLElement;
    if (target.closest(".ios-ok, input, textarea, .track")) return;
    const touch = event.touches[0];
    const dy = touch.clientY - startY;
    if (!dragging && Math.abs(dy) < 8) return;
    if (!ownsSheet(dy)) return;
    beginSheetDrag(touch.clientY);
    event.preventDefault();
  }, { passive: false });

  const finish = (event: PointerEvent) => {
    if (event.pointerId !== pointerId) return;
    pointerId = -1;
    if (!dragging) {
      mode = "none";
      return;
    }
    beginSheetDrag(event.clientY);
    const height = sheet.getBoundingClientRect().height;
    sheet.classList.remove("dragging");
    sheet.style.height = "";
    dragging = false;
    mode = "none";
    suppressClick = true;
    window.setTimeout(() => {
      suppressClick = false;
    }, 0);
    const medium = mediumHeight();
    const large = largeHeight();
    if (height < medium * 0.75) {
      closeMobileControls(paint);
      return;
    }
    controlsExpanded = height >= (medium + large) / 2;
    sheet.classList.toggle("expanded", controlsExpanded);
  };
  sheet.addEventListener("pointerup", finish);
  sheet.addEventListener("pointercancel", finish);
  sheet.addEventListener("click", (event) => {
    if (!suppressClick) return;
    suppressClick = false;
    event.preventDefault();
    event.stopPropagation();
  }, true);
}

function closeMobileControls(paint: () => void) {
  controlsOpen = false;
  controlsExpanded = false;
  paint();
}

function iosSection(title: string, rows: HTMLElement[]): HTMLElement {
  const section = el("section", "ios-section");
  if (title) {
    const heading = document.createElement("h2");
    heading.textContent = title;
    section.append(heading);
  }
  const box = el("div", "ios-group");
  box.append(...rows);
  section.append(box);
  return section;
}

function circleStep(icon: "minus-circle" | "plus-circle", label: string, action: () => void, disabled = false): HTMLButtonElement {
  const button = document.createElement("button");
  button.type = "button";
  button.className = "ios-circle";
  button.setAttribute("aria-label", label);
  button.disabled = disabled;
  button.append(appIcon(icon));
  button.addEventListener("click", action);
  return button;
}

function ensaioRows(song: SongDocument, prefs: ReturnType<typeof songPrefs>, paint: () => void): HTMLElement[] {
  const knownKey = song.key === "?" ? "" : song.key;
  const shownKey = knownKey ? transposeChord(knownKey, prefs.transpose) : "—";
  const row = el("div", "ios-row ios-stepper");
  const stack = el("div", "ios-stack");
  const key = document.createElement("strong");
  key.textContent = shownKey;
  const caption = document.createElement("span");
  caption.textContent = prefs.transpose === 0 ? "Original" : prefs.transpose > 0 ? `Tom +${prefs.transpose}` : `Tom ${prefs.transpose}`;
  stack.append(key, caption);
  row.append(
    circleStep("minus-circle", "Diminuir meio tom", () => shift(song, -1, paint)),
    stack,
    circleStep("plus-circle", "Aumentar meio tom", () => shift(song, 1, paint)),
  );
  const reset = document.createElement("button");
  reset.type = "button";
  reset.className = "ios-row ios-text-btn";
  reset.textContent = "Tom original";
  reset.disabled = prefs.transpose === 0;
  reset.addEventListener("click", () => {
    const next = songPrefs(user, song.id);
    next.transpose = 0;
    user.prefs[song.id] = next;
    saveUser(user);
    paint();
  });
  const rows: HTMLElement[] = [row, reset];
  const hint = capoPlayHint(knownKey, song.capo, prefs.transpose);
  if (hint) {
    const line = el("p", "ios-row ios-hint");
    line.textContent = hint;
    rows.push(line);
  }
  const present = instrumentsIn(song);
  if (present.length > 1) {
    const pick = el("div", "ios-row ios-instruments");
    for (const id of present) {
      const name = instruments.find((item) => item.id === id)?.name ?? "Instrumento";
      const option = document.createElement("button");
      option.type = "button";
      option.append(instrumentIcon(id));
      option.title = name;
      option.setAttribute("aria-label", name);
      option.setAttribute("aria-pressed", user.instrument === id ? "true" : "false");
      option.addEventListener("click", () => {
        user.instrument = id;
        saveUser(user);
        paint();
      });
      pick.append(option);
    }
    rows.push(pick);
  }
  return rows;
}

function tempoRows(paint: () => void): HTMLElement[] {
  metronome.setBPM(user.metronomeBPM);
  metronome.setBeats(user.metronomeBeats);
  const top = el("div", "ios-row ios-tempo-top");
  const meter = el("div", "ios-meter");
  const beats = document.createElement("b");
  beats.className = "ios-beats";
  beats.textContent = String(user.metronomeBeats);
  meter.append(
    circleStep("minus-circle", "Menos batidas no compasso", () => setBeats(user.metronomeBeats - 1, paint), user.metronomeBeats <= 1),
    beats,
    circleStep("plus-circle", "Mais batidas no compasso", () => setBeats(user.metronomeBeats + 1, paint), user.metronomeBeats >= 8),
  );
  const play = document.createElement("button");
  play.type = "button";
  play.className = "ios-play";
  play.addEventListener("click", () => {
    metronome.toggle();
    syncMetronomeView();
  });
  syncTempoPlay(play);
  top.append(meter, play);

  const dots = el("div", "ios-row beat-dots");
  renderBeatDots(dots);

  const bpmRow = el("div", "ios-row ios-bpm-row");
  const slider = trackInput("40", "240", "1", String(user.metronomeBPM));
  slider.classList.add("bpm-slider");
  slider.setAttribute("aria-label", "BPM");
  slider.addEventListener("input", () => setBPM(Number(slider.value)));
  bpmRow.append(
    circleStep("minus-circle", "Diminuir BPM", () => setBPM(user.metronomeBPM - 1), user.metronomeBPM <= 40),
    slider,
    circleStep("plus-circle", "Aumentar BPM", () => setBPM(user.metronomeBPM + 1), user.metronomeBPM >= 240),
  );
  const readout = el("p", "ios-row ios-bpm");
  readout.textContent = `${user.metronomeBPM} BPM`;
  const tap = document.createElement("button");
  tap.type = "button";
  tap.className = "ios-row ios-text-btn ios-center";
  tap.textContent = "Tap tempo";
  tap.setAttribute("aria-label", "Definir BPM tocando no ritmo");
  tap.addEventListener("click", () => {
    const next = metronome.tap();
    if (next != null) setBPM(next);
  });
  return [top, dots, bpmRow, readout, tap];
}

function leituraRows(songId: string, prefs: ReturnType<typeof songPrefs>, paint: () => void): HTMLElement[] {
  const mode = user.hideChords ? "lyrics" : user.contentMode === "chords" ? "chords" : "full";
  const modeRow = el("div", "ios-row");
  modeRow.append(segmented(
    [["Completa", "full"], ["Só letra", "lyrics"], ["Só acordes", "chords"]],
    mode,
    (value) => {
      if (value === "lyrics") {
        user.hideChords = true;
        user.contentMode = "full";
      } else if (value === "chords") {
        user.hideChords = false;
        user.contentMode = "chords";
      } else {
        user.hideChords = false;
        user.contentMode = "full";
      }
      page = 0;
      saveUser(user);
      paint();
    },
  ));

  const font = el("div", "ios-row ios-stepper");
  const stack = el("div", "ios-stack");
  const size = document.createElement("strong");
  size.textContent = `${user.fontSize} pt`;
  const caption = document.createElement("span");
  caption.textContent = "Fonte";
  stack.append(size, caption);
  font.append(
    circleStep("minus-circle", "Diminuir fonte", () => {
      user.fontSize = Math.max(11, user.fontSize - 1);
      saveUser(user);
      paint();
    }, user.fontSize <= 11),
    stack,
    circleStep("plus-circle", "Aumentar fonte", () => {
      user.fontSize = Math.min(28, user.fontSize + 1);
      saveUser(user);
      paint();
    }, user.fontSize >= 28),
  );

  const hiddenTab = user.hideTablature || prefs.hideTablature;
  const speed = el("div", "ios-row ios-speed");
  const speedLabel = document.createElement("span");
  speedLabel.textContent = "Velocidade";
  const slider = trackInput("0.4", "3", "0.1", String(user.scrollSpeed));
  const value = document.createElement("b");
  value.textContent = `${user.scrollSpeed.toFixed(1)}×`;
  slider.addEventListener("input", () => {
    user.scrollSpeed = Number(slider.value);
    value.textContent = `${user.scrollSpeed.toFixed(1)}×`;
    paintTrack(slider);
    saveUser(user);
  });
  speed.append(speedLabel, slider, value);

  return [
    modeRow,
    font,
    iosToggle("Diagramas", "grid", !user.hideDiagrams, () => {
      user.hideDiagrams = !user.hideDiagrams;
      saveUser(user);
      paint();
    }),
    iosToggle("Tablatura", "guitars", !hiddenTab, () => {
      const nextHidden = !hiddenTab;
      user.hideTablature = nextHidden;
      const next = songPrefs(user, songId);
      next.hideTablature = nextHidden;
      user.prefs[songId] = next;
      saveUser(user);
      paint();
    }),
    iosToggle("Simplificar acordes", "note", user.simplifyChords, () => {
      user.simplifyChords = !user.simplifyChords;
      saveUser(user);
      paint();
    }),
    iosToggle("Auto-scroll", null, autoScroll, () => setAutoScroll(!autoScroll), "autoscroll"),
    speed,
  ];
}

function presetRows(song: SongDocument, paint: () => void): HTMLElement[] {
  return [
    iosLink("Estudo", "book", () => applyPreset(song, false, paint)),
    iosLink("Palco", "mic", () => applyPreset(song, true, paint)),
  ];
}

function musicRows(song: SongDocument, paint: () => void): HTMLElement[] {
  const favorite = user.favorites.includes(song.id);
  const fav = iosLink(favorite ? "Favoritada" : "Favoritar", "heart", () => {
    toggleFavorite(song.id, false);
    paint();
  }, favorite);
  const playlist = iosLink("Adicionar à playlist", "bookmark", (event) => {
    event.stopPropagation();
    openPlaylistMenu(event.currentTarget as HTMLElement, song.id, () => paint());
  }, user.playlists.some((item) => item.songIds.includes(song.id)));
  const note = document.createElement("textarea");
  note.className = "ios-row ios-note";
  note.rows = 1;
  note.placeholder = "Nota (ex.: entrar baixo no refrão)";
  note.value = user.notes[song.id] ?? "";
  note.addEventListener("input", () => {
    user.notes[song.id] = note.value;
    saveUser(user);
  });
  const share = iosLink("Compartilhar cifra (texto)", "share", () => {
    const prefs = songPrefs(user, song.id);
    const text = songText(song, prefs.transpose, user.simplifyChords);
    if (navigator.share) void navigator.share({ text, title: song.title });
    else void navigator.clipboard?.writeText(text);
  });
  return [fav, playlist, note, share];
}

function awakeSection(paint: () => void): HTMLElement {
  const section = iosSection("", [
    iosToggle("Manter tela ligada", "sun", user.keepAwake, () => {
      user.keepAwake = !user.keepAwake;
      saveUser(user);
      void syncWakeLock();
      paint();
    }),
  ]);
  const footer = document.createElement("p");
  footer.className = "ios-footer";
  footer.textContent = "Impede que a tela hiberne enquanto o app estiver em primeiro plano.";
  section.append(footer);
  return section;
}

function iosToggle(title: string, icon: IconName | null, on: boolean, toggle: () => void, flag?: string): HTMLElement {
  const row = el("label", "ios-row ios-toggle");
  const label = document.createElement("span");
  if (icon) label.append(appIcon(icon, icon === "heart" && on));
  label.append(document.createTextNode(title));
  const input = document.createElement("input");
  input.type = "checkbox";
  input.checked = on;
  if (flag === "autoscroll") input.dataset.autoscrollToggle = "true";
  input.addEventListener("change", toggle);
  row.append(label, input);
  return row;
}

function iosLink(title: string, icon: IconName, action: (event: MouseEvent) => void, filled = false): HTMLButtonElement {
  const button = document.createElement("button");
  button.type = "button";
  button.className = "ios-row ios-link";
  button.append(appIcon(icon, filled), document.createTextNode(title));
  button.addEventListener("click", action);
  return button;
}

function inspectorHead(song: SongDocument, paint: () => void): HTMLElement {
  const head = el("div", "inspector-head");
  const text = el("div", "grow");
  const title = document.createElement("strong");
  title.textContent = song.title;
  const artist = el("span", "muted");
  artist.textContent = song.artist;
  text.append(title, artist);
  const isFavorite = user.favorites.includes(song.id);
  const favorite = iconButton(
    "heart",
    isFavorite ? "Remover dos favoritos" : "Favoritar",
    () => {
      toggleFavorite(song.id, false);
      paint();
    },
    false,
    isFavorite,
  );
  favorite.classList.add("heart");
  if (isFavorite) favorite.classList.add("on");
  const more = iconButton("more", "Mais ações", (event) => {
    event.stopPropagation();
    const items: MenuItem[] = user.playlists.map((playlist) => [
      playlist.name,
      () => {
        toggleMembership(playlist, song.id);
        paint();
      },
      playlist.songIds.includes(song.id) ? "check" : undefined,
    ]);
    if (!items.length) items.push(["Nenhuma playlist ainda", null]);
    items.push(["Copiar cifra", () => {
      const prefs = songPrefs(user, song.id);
      void navigator.clipboard?.writeText(songText(song, prefs.transpose, user.simplifyChords));
    }, "copy"]);
    openMenu(event.currentTarget as HTMLElement, items, true, "Playlist");
  });
  const close = iconButton("close", "Fechar controles", () => {
    controlsOpen = false;
    paint();
  });
  close.classList.add("close");
  head.append(text, favorite, more, close);
  return head;
}

function ensaio(song: SongDocument, prefs: ReturnType<typeof songPrefs>, paint: () => void): HTMLElement {
  const zone = el("div", "zone");
  zone.append(zoneLabel("Ensaio"));
  const knownKey = song.key === "?" ? "" : song.key;
  const shownKey = knownKey ? transposeChord(knownKey, prefs.transpose) : "—";
  const row = el("div", "transpose-row");
  const key = document.createElement("strong");
  key.textContent = shownKey;
  if (prefs.transpose !== 0) key.className = "shifted";
  const keyStack = el("div");
  keyStack.style.flex = "1";
  keyStack.style.textAlign = "center";
  const caption = el("div", "muted");
  caption.textContent = prefs.transpose === 0 ? "Original" : prefs.transpose > 0 ? `Tom +${prefs.transpose}` : `Tom ${prefs.transpose}`;
  keyStack.append(key, caption);
  const down = stepButton("minus", "Diminuir meio tom", () => shift(song, -1, paint));
  const up = stepButton("plus", "Aumentar meio tom", () => shift(song, 1, paint));
  row.append(down, keyStack, up);
  zone.append(row);
  const reset = document.createElement("button");
  reset.type = "button";
  reset.className = "reset-key";
  reset.textContent = "Tom original";
  reset.disabled = prefs.transpose === 0;
  reset.addEventListener("click", () => {
    const next = songPrefs(user, song.id);
    next.transpose = 0;
    user.prefs[song.id] = next;
    saveUser(user);
    paint();
  });
  zone.append(reset);
  const hint = capoPlayHint(knownKey, song.capo, prefs.transpose);
  if (hint) {
    const line = el("p", "capo-hint");
    line.textContent = hint;
    zone.append(line);
  }
  const present = instrumentsIn(song);
  if (present.length > 1) {
    const pick = el("div", "instrument-row");
    for (const id of present) {
      const name = instruments.find((item) => item.id === id)?.name ?? "Instrumento";
      const option = document.createElement("button");
      option.type = "button";
      option.append(instrumentIcon(id));
      option.title = name;
      option.setAttribute("aria-label", name);
      option.setAttribute("aria-pressed", user.instrument === id ? "true" : "false");
      option.addEventListener("click", () => {
        user.instrument = id;
        saveUser(user);
        paint();
      });
      pick.append(option);
    }
    zone.append(pick);
  }
  return zone;
}

function stepButton(icon: IconName, label: string, action: () => void, size = ""): HTMLButtonElement {
  const button = document.createElement("button");
  button.type = "button";
  button.className = size ? `key-step ${size}` : "key-step";
  button.setAttribute("aria-label", label);
  button.title = label;
  button.append(appIcon(icon));
  button.addEventListener("click", action);
  return button;
}

function tempo(paint: () => void): HTMLElement {
  const zone = el("div", "zone tempo");
  zone.append(zoneLabel("Tempo"));
  metronome.setBPM(user.metronomeBPM);
  metronome.setBeats(user.metronomeBeats);

  const top = el("div", "tempo-top");
  const play = document.createElement("button");
  play.type = "button";
  play.className = "tempo-play";
  play.addEventListener("click", () => {
    metronome.toggle();
    syncMetronomeView();
  });
  const meter = el("div", "meter");
  const fewer = stepButton("minus", "Menos batidas", () => setBeats(user.metronomeBeats - 1, paint), "xs");
  const more = stepButton("plus", "Mais batidas", () => setBeats(user.metronomeBeats + 1, paint), "xs");
  const signature = document.createElement("b");
  signature.textContent = `${user.metronomeBeats}/4`;
  fewer.disabled = user.metronomeBeats <= 1;
  more.disabled = user.metronomeBeats >= 8;
  meter.append(fewer, signature, more);
  const readout = el("div", "bpm-readout");
  const bpm = document.createElement("b");
  bpm.className = "bpm-value";
  bpm.textContent = String(user.metronomeBPM);
  const unit = document.createElement("span");
  unit.textContent = "BPM";
  readout.append(bpm, unit);
  top.append(play, meter, readout);

  const dots = el("div", "beat-dots");
  renderBeatDots(dots);

  const sliderRow = el("div", "tempo-slider");
  const down = stepButton("minus", "Diminuir BPM", () => setBPM(user.metronomeBPM - 1), "sm");
  const up = stepButton("plus", "Aumentar BPM", () => setBPM(user.metronomeBPM + 1), "sm");
  const slider = trackInput("40", "240", "1", String(user.metronomeBPM));
  slider.classList.add("bpm-slider");
  slider.setAttribute("aria-label", "BPM");
  down.disabled = user.metronomeBPM <= 40;
  up.disabled = user.metronomeBPM >= 240;
  slider.addEventListener("input", () => setBPM(Number(slider.value)));
  sliderRow.append(down, slider, up);

  const tap = document.createElement("button");
  tap.type = "button";
  tap.className = "tap-tempo";
  tap.title = "Toque no ritmo para definir o BPM";
  tap.append(tapGlyph(), document.createTextNode("Tap tempo"));
  tap.addEventListener("click", () => {
    const next = metronome.tap();
    if (next != null) setBPM(next);
  });

  zone.append(top, dots, sliderRow, tap);
  syncTempoPlay(play);
  return zone;
}

function setBPM(value: number) {
  user.metronomeBPM = clampBPM(value);
  metronome.setBPM(user.metronomeBPM);
  saveUser(user);
  const readout = document.querySelector(".bpm-value");
  if (readout) readout.textContent = String(user.metronomeBPM);
  const iosBpm = document.querySelector(".ios-bpm");
  if (iosBpm) iosBpm.textContent = `${user.metronomeBPM} BPM`;
  const slider = document.querySelector<HTMLInputElement>(".bpm-slider");
  if (slider && document.activeElement !== slider) slider.value = String(user.metronomeBPM);
  if (slider) paintTrack(slider);
  const steps = document.querySelectorAll<HTMLButtonElement>(".tempo-slider .key-step");
  if (steps[0]) steps[0].disabled = user.metronomeBPM <= 40;
  if (steps[1]) steps[1].disabled = user.metronomeBPM >= 240;
  const iosSteps = document.querySelectorAll<HTMLButtonElement>(".ios-bpm-row .ios-circle");
  if (iosSteps[0]) iosSteps[0].disabled = user.metronomeBPM <= 40;
  if (iosSteps[1]) iosSteps[1].disabled = user.metronomeBPM >= 240;
}

function setBeats(value: number, paint: () => void) {
  user.metronomeBeats = clampBeats(value);
  metronome.setBeats(user.metronomeBeats);
  saveUser(user);
  paint();
}

function syncMetronomeView() {
  document.querySelectorAll<HTMLElement>(".beat-dots").forEach(renderBeatDots);
  document.querySelectorAll<HTMLButtonElement>(".tempo-play, .ios-play").forEach(syncTempoPlay);
  refreshReaderOverlays();
}

function syncTempoPlay(button: HTMLButtonElement) {
  const name = metronome.running ? "stop" : "play";
  const label = metronome.running ? "Parar metrônomo" : "Iniciar metrônomo";
  button.setAttribute("aria-label", label);
  button.title = label;
  if (button.dataset.state === name) return;
  button.dataset.state = name;
  button.replaceChildren(appIcon(name));
}

function renderBeatDots(host: HTMLElement) {
  host.replaceChildren();
  for (let beat = 1; beat <= metronome.beats; beat += 1) {
    const dot = el("span", "beat-dot");
    if (beat === 1) dot.classList.add("downbeat");
    if (metronome.running && metronome.beat === beat) dot.classList.add("current");
    host.append(dot);
  }
  host.setAttribute("aria-label", metronome.running ? `Batida ${metronome.beat} de ${metronome.beats}` : "Metrônomo parado");
}

function tapGlyph(): SVGSVGElement {
  const svg = document.createElementNS("http://www.w3.org/2000/svg", "svg");
  svg.setAttribute("viewBox", "0 0 20 20");
  svg.setAttribute("class", "tap-glyph");
  svg.setAttribute("aria-hidden", "true");
  const hand = document.createElementNS("http://www.w3.org/2000/svg", "path");
  hand.setAttribute("fill", "currentColor");
  hand.setAttribute("d", "M8.1 9.5V4.7a1 1 0 0 1 2 0v4.1h.1V6.2a1 1 0 1 1 2 .1V9h.2V7.3a1 1 0 1 1 2 .15v2.3c0 .35-.06.8-.25 1.25-.55 1.7-2.05 2.9-3.85 2.9H9.3c-1.95 0-3.5-1.45-3.7-3.3l-.45-2.15a1 1 0 0 1 1.95-.45l1 1.75z");
  const arc = document.createElementNS("http://www.w3.org/2000/svg", "path");
  arc.setAttribute("fill", "none");
  arc.setAttribute("stroke", "currentColor");
  arc.setAttribute("stroke-width", "1.3");
  arc.setAttribute("stroke-linecap", "round");
  arc.setAttribute("d", "M14.3 3.4c.95.75 1.5 1.75 1.5 2.85");
  svg.append(hand, arc);
  return svg;
}

function trackInput(min: string, max: string, step: string, value: string): HTMLInputElement {
  const slider = document.createElement("input");
  slider.type = "range";
  slider.min = min;
  slider.max = max;
  slider.step = step;
  slider.value = value;
  slider.className = "track";
  paintTrack(slider);
  return slider;
}

function paintTrack(input: HTMLInputElement) {
  const min = Number(input.min);
  const max = Number(input.max);
  const span = max - min || 1;
  input.style.setProperty("--p", `${((Number(input.value) - min) / span) * 100}%`);
}

function leitura(song: SongDocument, prefs: ReturnType<typeof songPrefs>, paint: () => void): HTMLElement {
  const zone = el("div", "zone");
  zone.append(zoneLabel("Leitura"));
  const mode = user.hideChords ? "lyrics" : user.contentMode === "chords" ? "chords" : "full";
  zone.append(labeled("Conteúdo", segmented(
    [["Completa", "full"], ["Letra", "lyrics"], ["Acordes", "chords"]],
    mode,
    (value) => {
      if (value === "lyrics") {
        user.hideChords = true;
        user.contentMode = "full";
      } else if (value === "chords") {
        user.hideChords = false;
        user.contentMode = "chords";
      } else {
        user.hideChords = false;
        user.contentMode = "full";
      }
      page = 0;
      saveUser(user);
      paint();
    },
  )));
  if (!isMobile()) zone.append(labeled("Página", segmented(
    [["Páginas", "pages"], ["Scroll", "continuous"]],
    user.scrollMode,
    (value) => {
      user.scrollMode = value as UserState["scrollMode"];
      if (user.scrollMode === "pages") setAutoScroll(false);
      page = 0;
      saveUser(user);
      paint();
    },
  )));
  if (!isMobile() && user.scrollMode === "pages") {
    zone.append(labeled("Colunas", segmented(
      [["1", "1"], ["2", "2"], ["3", "3"]],
      String(user.columnCount),
      (value) => {
        user.columnCount = Number(value);
        page = 0;
        saveUser(user);
        paint();
      },
    )));
  } else {
    const speed = el("div", "slider-row");
    const slider = trackInput("0.4", "3", "0.1", String(user.scrollSpeed));
    const value = document.createElement("b");
    value.className = "speed";
    value.textContent = `${user.scrollSpeed.toFixed(1)}×`;
    slider.addEventListener("input", () => {
      user.scrollSpeed = Number(slider.value);
      value.textContent = `${user.scrollSpeed.toFixed(1)}×`;
      paintTrack(slider);
      saveUser(user);
    });
    speed.append(slider, value);
    const auto = document.createElement("button");
    auto.type = "button";
    auto.className = "auto-scroll";
    auto.dataset.autoscroll = "true";
    auto.title = "Atalho: S";
    fillAutoScroll(auto);
    auto.addEventListener("click", () => setAutoScroll(!autoScroll));
    const block = labeled("Velocidade", speed);
    block.append(auto);
    zone.append(block);
  }
  const font = el("div", "slider-row");
  const small = el("span", "a-small");
  small.textContent = "A";
  const big = el("span", "a-large");
  big.textContent = "A";
  const slider = trackInput("11", "28", "1", String(user.fontSize));
  const value = document.createElement("b");
  value.className = "size";
  value.textContent = String(user.fontSize);
  slider.addEventListener("input", () => {
    user.fontSize = Number(slider.value);
    value.textContent = slider.value;
    paintTrack(slider);
    const sheet = document.querySelector<HTMLElement>(".sheet");
    if (sheet) sheet.style.fontSize = `${user.fontSize}px`;
  });
  slider.addEventListener("change", () => {
    saveUser(user);
    page = 0;
    paint();
  });
  font.append(small, slider, big, value);
  zone.append(labeled("Texto", font));
  const hiddenTab = user.hideTablature || prefs.hideTablature;
  const switches = el("div", "switch-box");
  switches.append(
    switchRow("Diagramas", !user.hideDiagrams, () => {
      user.hideDiagrams = !user.hideDiagrams;
      saveUser(user);
      paint();
    }),
    switchRow("Tablatura", !hiddenTab, () => {
      const nextHidden = !hiddenTab;
      user.hideTablature = nextHidden;
      const next = songPrefs(user, song.id);
      next.hideTablature = nextHidden;
      user.prefs[song.id] = next;
      saveUser(user);
      paint();
    }),
    switchRow("Simplificar acordes", user.simplifyChords, () => {
      user.simplifyChords = !user.simplifyChords;
      saveUser(user);
      paint();
    }),
  );
  zone.append(switches);
  return zone;
}

function readerFooter(song: SongDocument, paint: () => void): HTMLElement {
  const footer = el("div", "inspector-footer");
  const presets = el("div", "preset-row");
  presets.append(
    presetButton("Estudo", "book", "Diagramas ligados, cifra completa", () => applyPreset(song, false, paint)),
    presetButton("Palco", "mic", "Só acordes, sem diagramas, tela ligada", () => applyPreset(song, true, paint)),
  );
  footer.append(presets, keepAwakeRow(paint));
  return footer;
}

function keepAwakeRow(paint: () => void): HTMLElement {
  const row = el("div", "awake-row");
  const label = document.createElement("span");
  label.append(svgIcon("sun"), document.createTextNode("Manter tela ligada"));
  const input = document.createElement("input");
  input.type = "checkbox";
  input.checked = user.keepAwake;
  input.title = "Impede que a tela hiberne enquanto a página estiver em primeiro plano.";
  input.addEventListener("change", () => {
    user.keepAwake = input.checked;
    saveUser(user);
    void syncWakeLock();
    paint();
  });
  row.append(label, input);
  return row;
}

let wakeLock: WakeLockSentinel | null = null;

async function syncWakeLock() {
  if (!user?.keepAwake || document.visibilityState !== "visible") {
    const current = wakeLock;
    wakeLock = null;
    await current?.release().catch(() => {});
    return;
  }
  if (wakeLock || !("wakeLock" in navigator)) return;
  try {
    wakeLock = await navigator.wakeLock.request("screen");
    wakeLock.addEventListener("release", () => {
      wakeLock = null;
      if (user?.keepAwake && document.visibilityState === "visible") void syncWakeLock();
    });
  } catch {
    wakeLock = null;
  }
}

function applyPreset(song: SongDocument, stage: boolean, paint: () => void) {
  user.hideDiagrams = stage;
  user.hideTablature = stage;
  user.hideChords = false;
  user.simplifyChords = false;
  user.contentMode = stage ? "chords" : "full";
  if (stage) user.keepAwake = true;
  const next = songPrefs(user, song.id);
  next.hideTablature = stage;
  user.prefs[song.id] = next;
  page = 0;
  saveUser(user);
  if (stage) void syncWakeLock();
  paint();
}

function shift(song: SongDocument, by: number, paint: () => void) {
  const next = songPrefs(user, song.id);
  next.transpose = Math.max(-11, Math.min(11, next.transpose + by));
  user.prefs[song.id] = next;
  saveUser(user);
  paint();
}

function fillAutoScroll(button: HTMLButtonElement) {
  button.replaceChildren(
    svgIcon(autoScroll ? "pause" : "play"),
    document.createTextNode(autoScroll ? "Pausar auto-scroll" : "Auto-scroll"),
  );
}

function setAutoScroll(on: boolean) {
  autoScroll = on && (isMobile() || user.scrollMode === "continuous");
  window.clearInterval(autoTimer);
  const button = document.querySelector<HTMLButtonElement>("[data-autoscroll]");
  if (button) fillAutoScroll(button);
  const toggle = document.querySelector<HTMLInputElement>("[data-autoscroll-toggle]");
  if (toggle) toggle.checked = autoScroll;
  refreshReaderOverlays();
  if (!autoScroll) return;
  autoTimer = window.setInterval(() => {
    const scroller = document.querySelector<HTMLElement>(".shell.mobile .sheet-scroll");
    if (scroller) {
      if (scroller.scrollTop + scroller.clientHeight >= scroller.scrollHeight - 2) {
        setAutoScroll(false);
        return;
      }
      scroller.scrollTop += user.fontSize * 1.55;
      return;
    }
    const reachedEnd = window.scrollY + window.innerHeight >= document.documentElement.scrollHeight - 2;
    if (reachedEnd) {
      setAutoScroll(false);
      return;
    }
    window.scrollBy(0, user.fontSize * 1.55);
  }, Math.max(120, 900 / user.scrollSpeed));
}

async function loadSong(ref: SongRef): Promise<SongDocument> {
  const cached = songCache.get(ref.file);
  if (cached) return cached;
  const response = await fetch(`${base}data/${ref.file}`);
  if (!response.ok) throw new Error(ref.file);
  const bytes = new Uint8Array(await response.arrayBuffer());
  const text = bytes[0] === 0x1f && bytes[1] === 0x8b
    ? await new Response(new Blob([bytes]).stream().pipeThrough(new DecompressionStream("gzip"))).text()
    : new TextDecoder().decode(bytes);
  const song = JSON.parse(text) as SongDocument;
  songCache.set(ref.file, song);
  return song;
}

function openSong(id: string, playlist?: { name: string; ids: string[] }) {
  queue = playlist && playlist.ids.length > 1 ? playlist : null;
  page = 0;
  controlsOpen = false;
  setAutoScroll(false);
  navigate(`song/${encodeURIComponent(id)}`);
}

function stepPerformance(delta: number) {
  if (!queue) return;
  const current = decodeURIComponent(location.hash.replace(/^#\/?song\//, ""));
  const index = queue.ids.indexOf(current);
  const next = queue.ids[index + delta];
  if (!next) return;
  page = 0;
  setAutoScroll(false);
  navigate(`song/${encodeURIComponent(next)}`);
}

function toggleFavorite(id: string, redraw: boolean) {
  const index = user.favorites.indexOf(id);
  if (index >= 0) user.favorites.splice(index, 1);
  else user.favorites.unshift(id);
  saveUser(user);
  if (redraw) draw();
}

function toggleMembership(playlist: Playlist, songId: string) {
  const index = playlist.songIds.indexOf(songId);
  if (index >= 0) playlist.songIds.splice(index, 1);
  else playlist.songIds.push(songId);
  saveUser(user);
  if (location.hash.startsWith("#/playlist/")) draw();
}

function createPlaylist(name: string, songId?: string) {
  const trimmed = name.trim();
  if (!trimmed) return;
  const id = user.playlists.reduce((max, playlist) => Math.max(max, playlist.id), 0) + 1;
  user.playlists.unshift({ id, name: trimmed, songIds: songId ? [songId] : [] });
  saveUser(user);
  draw();
}

function reorderPlaylist(playlist: Playlist, sourceId: string, targetId: string) {
  const from = playlist.songIds.indexOf(sourceId);
  const to = playlist.songIds.indexOf(targetId);
  if (from < 0 || to < 0 || from === to) return;
  const [moved] = playlist.songIds.splice(from, 1);
  playlist.songIds.splice(to, 0, moved);
  saveUser(user);
  draw();
}

function navigate(path: string) {
  location.hash = path ? `#/${path}` : "#/";
}

function continueCard(song: SongRef): HTMLElement {
  const node = songButton(song);
  node.className = "continue";
  node.querySelector(".grow")?.prepend(kicker("Continuar"));
  const mark = el("span", "chevron");
  mark.append(svgIcon("chevron"));
  node.append(mark);
  return node;
}

function songButton(song: SongRef, onClick?: () => void): HTMLButtonElement {
  const node = document.createElement("button");
  node.type = "button";
  node.className = "card";
  const artist = artistOf(song);
  node.append(avatar(song.artist, artist?.imageURL ?? null, false));
  const text = el("span", "grow");
  const title = document.createElement("strong");
  title.textContent = song.title;
  const subtitle = el("span", "muted");
  subtitle.textContent = song.artist;
  text.append(title, subtitle);
  node.append(text);
  node.addEventListener("click", () => {
    if (onClick) onClick();
    else openSong(song.id);
  });
  return node;
}

function songListRows(songs: SongRef[], open: (song: SongRef) => void): HTMLElement {
  const list = el("div", "rows");
  for (const song of songs) {
    list.append(libraryRow({
      title: song.title,
      subtitle: song.artist,
      cover: artistOf(song),
      open: () => open(song),
    }));
  }
  return list;
}

function libraryRow(options: {
  title: string;
  subtitle: string;
  version?: CifraVersion;
  cover?: Artist | null;
  songId?: string;
  compact?: boolean;
  media?: boolean;
  open?: () => void;
  draggable?: boolean;
  dragId?: string;
  onDrop?: (sourceId: string) => void;
  remove?: () => void;
}): HTMLElement {
  const row = el("div", options.compact ? "row compact" : options.media ? "row media" : "row");
  const main = document.createElement("button");
  main.type = "button";
  main.className = "row-main";
  if (options.cover) main.append(avatar(options.cover.name, options.cover.imageURL, false));
  const text = el("span", "grow");
  const title = document.createElement("strong");
  title.textContent = options.title;
  text.append(title);
  if (options.version) {
    const line = el("span", "playing");
    if (options.subtitle) line.append(document.createTextNode(options.subtitle));
    line.append(versionMark(options.version));
    text.append(line);
  } else if (options.subtitle) {
    const subtitle = el("span", "muted");
    subtitle.textContent = options.subtitle;
    text.append(subtitle);
  }
  main.append(text);
  if (options.open) main.addEventListener("click", options.open);
  row.append(main);
  if (options.songId) row.append(rowActions(row, options.songId));
  if (options.remove) {
    const remove = iconButton("trash", "Remover da playlist", (event) => {
      event.stopPropagation();
      options.remove?.();
    });
    remove.classList.add("row-actions");
    row.append(remove);
  }
  if (options.draggable && options.dragId && options.onDrop) {
    row.draggable = true;
    row.addEventListener("dragstart", (event) => {
      dragSongId = options.dragId ?? "";
      event.dataTransfer?.setData("text/plain", dragSongId);
    });
    row.addEventListener("dragover", (event) => event.preventDefault());
    row.addEventListener("drop", (event) => {
      event.preventDefault();
      options.onDrop?.(dragSongId);
    });
  }
  return row;
}

function rowActions(row: HTMLElement, songId: string): HTMLElement {
  const actions = el("div", "row-actions");
  const heart = iconButton("heart", "Favoritar", (event) => {
    event.stopPropagation();
    toggleFavorite(songId, false);
    heart.classList.toggle("on", user.favorites.includes(songId));
    setGlyphFilled(heart, "heart", user.favorites.includes(songId));
  });
  heart.classList.add("heart");
  if (user.favorites.includes(songId)) {
    heart.classList.add("on");
    setGlyphFilled(heart, "heart", true);
  }
  const bookmark = iconButton("bookmark", "Salvar na playlist", (event) => {
    event.stopPropagation();
    openPlaylistMenu(bookmark, songId, () => {
      const saved = user.playlists.some((playlist) => playlist.songIds.includes(songId));
      bookmark.classList.toggle("on", saved);
      setGlyphFilled(bookmark, "bookmark", saved);
      row.classList.add("menu-open");
    });
    row.classList.add("menu-open");
  });
  if (user.playlists.some((playlist) => playlist.songIds.includes(songId))) {
    bookmark.classList.add("on");
    setGlyphFilled(bookmark, "bookmark", true);
  }
  actions.append(heart, bookmark);
  return actions;
}

function openPlaylistMenu(anchor: HTMLElement, songId: string, refresh: () => void) {
  closePop();
  const pop = el("div", "pop");
  if (!user.playlists.length) pop.append(menuButton("Nenhuma playlist ainda", () => {}));
  for (const playlist of user.playlists) {
    const checked = playlist.songIds.includes(songId);
    pop.append(menuButton(playlist.name, () => {
      toggleMembership(playlist, songId);
      refresh();
    }, checked ? "check" : undefined));
  }
  pop.append(document.createElement("hr"));
  pop.append(menuButton("Nova playlist", () => {
    const song = data.songsById.get(songId);
    promptDialog("Nova playlist", song ? `${song.title} será adicionada à playlist.` : "Dê um nome para a playlist.", "", "Criar", (name) => {
      createPlaylist(name, songId);
    });
  }));
  placePop(pop, anchor);
}

function artistRows(artists: Artist[]): HTMLElement {
  const list = el("div", "rows");
  for (const artist of artists) {
    list.append(libraryRow({
      title: artist.name,
      subtitle: countText(Math.max(savedCounts.get(artist.id) ?? 0, artist.catalogCount ?? 0)),
      cover: artist,
      open: () => navigate(`artist/${artist.id}`),
    }));
  }
  return list;
}

let homeArtistGenre: string | null = null;

function artistGenres(): string[] {
  const genres = new Set<string>();
  for (const artist of data.index.artists) {
    if (artist.genre) genres.add(artist.genre);
  }
  return [...genres].sort((a, b) => a.localeCompare(b, "pt-BR"));
}

function homeArtistsFiltered(letter: string | null): Artist[] {
  const pool = letter
    ? data.index.artists.filter((artist) => initialLetter(artist.name) === letter)
    : recentArtists(data, user);
  const byGenre = homeArtistGenre ? pool.filter((artist) => artist.genre === homeArtistGenre) : pool;
  return byGenre.slice(0, 9);
}

function artistHeader(selected: string | null): HTMLElement {
  const header = el("div", "section-title artist-title");
  const title = document.createElement("h2");
  title.textContent = "Artistas";
  header.append(title);
  const apply = (letter: string | null) => {
    const col = header.parentElement;
    if (!col) return;
    const shown = homeArtistsFiltered(letter);
    let rows: HTMLElement;
    if (shown.length) {
      rows = artistRows(shown);
    } else {
      rows = el("div", "rows");
      rows.append(unavailable("artists", "Nenhum artista", "Nenhum artista nesse estilo e letra.", "mid"));
    }
    col.querySelector(":scope > .rows")?.replaceWith(rows);
    header.replaceWith(artistHeader(letter));
  };
  const genres = artistGenres();
  if (genres.length) {
    const genreRow = el("div", "artist-genres");
    const all = button("Todos", () => {
      homeArtistGenre = null;
      apply(selected);
    });
    all.className = pillClass("Todos", false);
    all.setAttribute("aria-pressed", homeArtistGenre === null ? "true" : "false");
    genreRow.append(all);
    for (const genre of genres) {
      const node = button(genre, () => {
        homeArtistGenre = genre;
        apply(selected);
      });
      node.className = pillClass(genre, false);
      node.setAttribute("aria-pressed", homeArtistGenre === genre ? "true" : "false");
      genreRow.append(node);
    }
    header.append(genreRow);
  }
  const names = letters(data.index.artists.map((artist) => artist.name));
  header.append(letterBar(names, selected, apply));
  return header;
}

function pillClass(label: string, roomy: boolean): string {
  if (roomy) return "pill tag";
  return label.length > 1 ? "pill wide" : "pill";
}

function letterBar(
  names: string[],
  selected: string | null,
  onPick: (letter: string | null) => void,
  allLabel = "Recentes",
  roomy = false,
): HTMLElement {
  const bar = el("div", roomy ? "letters tags" : "letters");
  const all = button(allLabel, () => onPick(null));
  all.className = pillClass(allLabel, roomy);
  all.setAttribute("aria-pressed", selected === null ? "true" : "false");
  bar.append(all);
  for (const name of names) {
    const node = button(name, () => onPick(name));
    node.className = pillClass(name, roomy);
    node.setAttribute("aria-pressed", selected === name ? "true" : "false");
    bar.append(node);
  }
  return bar;
}

function listSearch(value: string, onInput: (value: string) => void): HTMLElement {
  const field = el("div", "list-search");
  field.append(svgIcon("search"));
  const input = document.createElement("input");
  input.type = "search";
  input.placeholder = "Buscar músicas…";
  input.value = value;
  const clear = iconButton("clear", "Limpar busca", () => {
    input.value = "";
    clear.hidden = true;
    onInput("");
  });
  clear.hidden = !value;
  input.addEventListener("input", () => {
    clear.hidden = !input.value;
    onInput(input.value);
  });
  field.append(input, clear);
  return field;
}

function glassButton(icon: IconName, label: string, onClick: () => void): HTMLButtonElement {
  const node = document.createElement("button");
  node.type = "button";
  node.className = "glass-circle";
  node.setAttribute("aria-label", label);
  node.append(svgIcon(icon));
  node.addEventListener("click", onClick);
  return node;
}

function artistCountLine(artist: Artist): string {
  const saved = savedCounts.get(artist.id) ?? 0;
  const total = Math.max(saved, artist.catalogCount ?? saved);
  if (total === 0) return "Nenhuma música";
  if (saved === total) return countText(total);
  return `${countText(total)} · ${saved} salvas`;
}

function artistOf(song: SongRef): Artist | null {
  return data.artistsById.get(song.artistId) ?? null;
}

function playingCaption(song: SongRef): string {
  const parts: string[] = [];
  if (song.key) parts.push(`Tom ${song.key}`);
  if (song.capo > 0) parts.push(`Capo ${song.capo}`);
  return parts.join(" · ");
}

function versionName(version: CifraVersion): string {
  if (version === "simplified") return "Simplificada";
  if (version === "bass") return "Baixo";
  if (version === "drums") return "Bateria";
  if (version === "other") return "Outra versão";
  return "Cifra";
}

function versionMark(version: CifraVersion): HTMLElement {
  const mark = el("span", "version-mark");
  mark.title = versionName(version);
  if (version === "cifra") mark.append(appIcon("guitars"));
  else {
    if (version === "simplified") mark.classList.add("simplified");
    mark.textContent = versionGlyph(version);
  }
  return mark;
}

function versionGlyph(version: CifraVersion): string {
  if (version === "simplified") return "≡";
  if (version === "bass") return "♬";
  if (version === "drums") return "◉";
  return "♪";
}

type MenuItem = [string, (() => void) | null, IconName?];

function openMenu(anchor: HTMLElement, items: MenuItem[], separateLast = true, section?: string) {
  closePop();
  const pop = el("div", "pop");
  if (section) {
    const label = el("p", "pop-label");
    label.textContent = section;
    pop.append(label);
  }
  items.forEach(([label, action, icon], index) => {
    if (separateLast && index === items.length - 1 && items.length > 1) pop.append(document.createElement("hr"));
    const node = menuButton(label, action, icon);
    if (label.startsWith("Excluir")) node.classList.add("danger");
    pop.append(node);
  });
  placePop(pop, anchor);
}

function menuButton(label: string, action: (() => void) | null, icon?: IconName): HTMLButtonElement {
  const node = document.createElement("button");
  node.type = "button";
  const slot = el("span", "menu-icon");
  if (icon) slot.append(svgIcon(icon));
  node.append(slot, document.createTextNode(label));
  if (!action) {
    node.disabled = true;
    return node;
  }
  node.addEventListener("click", (event) => {
    event.stopPropagation();
    closePop();
    action();
  });
  return node;
}

function placePop(pop: HTMLElement, anchor: HTMLElement) {
  document.body.append(pop);
  const rect = anchor.getBoundingClientRect();
  const width = pop.offsetWidth;
  const height = pop.offsetHeight;
  pop.style.left = `${Math.max(8, Math.min(rect.left, window.innerWidth - width - 8))}px`;
  const below = rect.bottom + 6;
  pop.style.top = `${below + height > window.innerHeight - 8 ? Math.max(8, rect.top - height - 6) : below}px`;
}

function closePop() {
  document.querySelectorAll(".pop").forEach((node) => node.remove());
  document.querySelectorAll(".row.menu-open").forEach((node) => node.classList.remove("menu-open"));
}

function promptDialog(title: string, message: string, initial: string, confirmLabel: string, onYes: (value: string) => void) {
  const scrim = el("div", "spotlight-scrim");
  const box = el("div", "dialog");
  const heading = document.createElement("h2");
  heading.textContent = title;
  const input = document.createElement("input");
  input.value = initial;
  const actions = el("div", "dialog-actions");
  const cancel = button("Cancelar", () => scrim.remove());
  const ok = button(confirmLabel, () => {
    const value = input.value.trim();
    scrim.remove();
    if (value) onYes(value);
  });
  ok.className = "primary";
  actions.append(cancel, ok);
  box.append(heading);
  if (message) box.append(p(message));
  box.append(input, actions);
  scrim.append(box);
  scrim.addEventListener("click", (event) => {
    if (event.target === scrim) scrim.remove();
  });
  document.body.append(scrim);
  queueMicrotask(() => {
    input.focus();
    input.select();
  });
}

function confirmDialog(title: string, message: string, onYes: () => void) {
  const scrim = el("div", "spotlight-scrim");
  const box = el("div", "dialog");
  const heading = document.createElement("h2");
  heading.textContent = title;
  const actions = el("div", "dialog-actions");
  const cancel = button("Cancelar", () => scrim.remove());
  const ok = button("Excluir", () => {
    scrim.remove();
    onYes();
  });
  ok.className = "danger";
  actions.append(cancel, ok);
  box.append(heading, p(message), actions);
  scrim.append(box);
  scrim.addEventListener("click", (event) => {
    if (event.target === scrim) scrim.remove();
  });
  document.body.append(scrim);
}

function labeled(title: string, control: HTMLElement): HTMLElement {
  const wrap = el("div", "labeled");
  const label = document.createElement("span");
  label.textContent = title;
  wrap.append(label, control);
  return wrap;
}

function segmented(options: [string, string][], selected: string, onPick: (value: string) => void): HTMLElement {
  const bar = el("div", "segmented");
  for (const [label, value] of options) {
    const option = document.createElement("button");
    option.type = "button";
    option.textContent = label;
    option.setAttribute("aria-pressed", value === selected ? "true" : "false");
    option.addEventListener("click", () => onPick(value));
    bar.append(option);
  }
  return bar;
}

function presetButton(title: string, icon: IconName, help: string, action: () => void): HTMLButtonElement {
  const node = document.createElement("button");
  node.type = "button";
  node.title = help;
  node.append(svgIcon(icon), document.createTextNode(title));
  node.addEventListener("click", action);
  return node;
}

function zoneLabel(title: string): HTMLElement {
  const node = el("p", "zone-label");
  node.textContent = title;
  return node;
}

function zoneRule(): HTMLElement {
  return el("div", "zone-rule");
}

function switchRow(title: string, on: boolean, toggle: () => void): HTMLElement {
  const row = el("div", "switch-row");
  const label = document.createElement("span");
  label.textContent = title;
  const input = document.createElement("input");
  input.type = "checkbox";
  input.checked = on;
  input.addEventListener("change", toggle);
  row.append(label, input);
  return row;
}

function avatarInitials(name: string): string {
  const parts = name.split(/[\s-]+/).filter((part) => part.length > 0);
  if (parts.length >= 2) return (parts[0][0] + parts[1][0]).toUpperCase();
  return (name.slice(0, 2) || "?").toUpperCase();
}

function avatar(name: string, imageURL: string | null, _large: boolean): HTMLElement {
  if (imageURL) {
    const image = document.createElement("img");
    image.className = "avatar";
    image.alt = "";
    image.src = imageURL;
    image.addEventListener("error", () => image.replaceWith(fallback(name)));
    return image;
  }
  return fallback(name);
  function fallback(label: string): HTMLElement {
    const node = el("span", "avatar-fallback");
    node.textContent = avatarInitials(label);
    return node;
  }
}

function kicker(text: string): HTMLElement {
  const node = el("span", "kicker");
  node.textContent = text;
  return node;
}

function button(text: string, onClick: () => void): HTMLButtonElement {
  const node = document.createElement("button");
  node.type = "button";
  node.textContent = text;
  node.addEventListener("click", onClick);
  return node;
}

function bold(text: string): HTMLElement {
  const node = document.createElement("b");
  node.textContent = text;
  return node;
}

function unavailable(icon: IconName, title: string, message: string, size: "tall" | "mid"): HTMLElement {
  const empty = el("div", `empty-state ${size}`);
  const mark = appIcon(icon);
  mark.classList.add("empty-mark");
  const heading = document.createElement("strong");
  heading.textContent = title;
  empty.append(mark, heading, p(message));
  return empty;
}

function p(text: string): HTMLElement {
  const node = el("p", "muted");
  node.textContent = text;
  return node;
}

function el(tag: string, className = ""): HTMLElement {
  const node = document.createElement(tag);
  if (className) node.className = className;
  return node;
}

function chevronHeader(title: string, path: string): HTMLElement {
  const header = el("div", "section-title");
  const node = document.createElement("button");
  node.type = "button";
  node.append(document.createTextNode(title), svgIcon("chevron"));
  node.addEventListener("click", () => navigate(path));
  header.append(node);
  return header;
}

function iconButton(
  name: IconName,
  label: string,
  onClick: (event: MouseEvent) => void,
  pressed = false,
  filled = false,
): HTMLButtonElement {
  const node = document.createElement("button");
  node.type = "button";
  node.className = "icon-btn";
  node.setAttribute("aria-label", label);
  if (pressed) node.setAttribute("aria-pressed", "true");
  node.append(appIcon(name, filled));
  node.addEventListener("click", onClick);
  return node;
}

const UKULELE_BODY = "M19.668 1.7C19.8443 1.4739 20.1091 1.3343 20.3953 1.3167C20.6814 1.2991 20.9614 1.4052 21.164 1.608L22.391 2.834C22.5937 3.0368 22.6996 3.3168 22.6818 3.603C22.664 3.8891 22.5242 4.1539 22.298 4.33L20.707 5.568C20.3933 5.8125 19.9645 5.8478 19.615 5.658L17.81 7.463Q18.288 8.019 18.696 8.631L18.813 8.807C19.6581 10.0743 19.7101 11.7116 18.947 13.03L18.667 13.513C17.0985 16.2222 15.1834 18.7152 12.97 20.929C11.8037 22.0944 10.0063 22.3457 8.565 21.545C5.9981 20.1179 3.8817 18.0011 2.455 15.434C1.655 13.994 1.905 12.194 3.07 11.03C5.2837 8.8163 7.7768 6.9008 10.486 5.332L10.969 5.052C12.2874 4.2889 13.9247 4.3409 15.192 5.186L15.368 5.303Q15.981 5.712 16.537 6.19L18.343 4.384C18.1522 4.0346 18.1867 3.6053 18.431 3.291Z M15.258 7.468C14.9739 7.2297 14.6768 7.0073 14.368 6.802L14.193 6.685C13.4959 6.2199 12.5952 6.1913 11.87 6.611L11.387 6.891C8.8134 8.381 6.445 10.2004 4.342 12.303C3.7438 12.9005 3.6151 13.8226 4.027 14.561C5.2906 16.8341 7.1649 18.7084 9.438 19.972C10.178 20.382 11.1 20.253 11.696 19.657C13.7986 17.554 15.618 15.1856 17.108 12.612L17.388 12.129C17.808 11.404 17.7797 10.5032 17.315 9.806L17.197 9.631C16.992 9.3222 16.77 9.0251 16.532 8.741L15.062 10.211C15.3193 11.1007 14.9321 12.0507 14.1262 12.507C13.3202 12.9633 12.3064 12.8067 11.6759 12.1283C11.0453 11.4499 10.963 10.4274 11.4769 9.6569C11.9908 8.8864 12.9664 8.5695 13.835 8.891Z";
const UKULELE_BAR = "M7.99 12.475C7.7948 12.2798 7.4782 12.2798 7.283 12.475L6.93 12.828C6.7348 13.0232 6.7348 13.3398 6.93 13.535L10.465 17.071C10.6602 17.2662 10.9768 17.2662 11.172 17.071L11.526 16.717C11.7212 16.5218 11.7212 16.2052 11.526 16.01Z";
const CAVACO_BODY = "M19.667 1.7C19.8433 1.4736 20.1083 1.3338 20.3947 1.3162C20.6812 1.2986 20.9613 1.4049 21.164 1.608L22.391 2.834C22.5936 3.0369 22.6993 3.317 22.6813 3.6032C22.6633 3.8894 22.5234 4.154 22.297 4.33L20.707 5.568C20.3933 5.8117 19.9651 5.8467 19.616 5.657L18.046 7.225C18.93 8.285 19.601 9.55 19.745 10.807C19.829 11.549 19.739 12.368 19.309 13.116C18.872 13.874 18.166 14.418 17.279 14.744C16.575 15.002 16.469 15.519 16.249 16.669L16.247 16.67C15.987 18.035 15.419 19.11 14.595 19.864C13.77 20.618 12.75 20.994 11.685 21.064C9.587 21.202 7.287 20.166 5.56 18.44C3.834 16.713 2.798 14.413 2.936 12.315C3.006 11.25 3.382 10.23 4.136 9.405C4.889 8.581 5.964 8.014 7.33 7.752C8.48 7.532 8.997 7.426 9.256 6.722C9.582 5.834 10.126 5.129 10.884 4.692C11.632 4.262 12.451 4.17 13.193 4.255C14.443 4.398 15.708 5.068 16.772 5.953L18.342 4.384C18.1512 4.0346 18.1857 3.6053 18.43 3.291Z M12.99 6.044C12.531 5.992 12.12 6.058 11.784 6.251C11.453 6.442 11.154 6.779 10.947 7.342C10.281 9.155 8.573 9.348 7.669 9.521C6.609 9.724 5.909 10.136 5.465 10.621C5.023 11.104 4.78 11.721 4.733 12.434C4.637 13.891 5.377 15.71 6.834 17.167C8.292 18.625 10.111 19.365 11.568 19.269C12.281 19.222 12.898 18.979 13.381 18.537C13.866 18.093 14.278 17.394 14.481 16.332C14.654 15.428 14.847 13.721 16.66 13.055C17.223 12.848 17.56 12.549 17.75 12.218C17.944 11.882 18.01 11.471 17.957 11.012C17.869 10.24 17.437 9.342 16.768 8.505L15.062 10.212C15.318 11.0891 14.9467 12.0281 14.1601 12.493C13.3736 12.9578 12.3719 12.8302 11.727 12.183C11.065 11.5184 10.9539 10.483 11.4597 9.6931C11.9655 8.9031 12.9524 8.5708 13.833 8.894L15.493 7.233C14.653 6.563 13.754 6.132 12.99 6.044Z";
const CAVACO_BAR = "M7.788 11.973C7.9832 11.7778 8.2998 11.7778 8.495 11.973L12.03 15.509C12.2252 15.7042 12.2252 16.0208 12.03 16.216L11.676 16.57C11.4808 16.7652 11.1642 16.7652 10.969 16.57L7.434 13.035C7.2388 12.8398 7.2388 12.5232 7.434 12.328Z";

function instrumentIcon(id: number): HTMLElement | SVGSVGElement {
  if (id !== 9 && id !== 10 && id !== 12) return appIcon("guitars");
  const svg = document.createElementNS("http://www.w3.org/2000/svg", "svg");
  svg.setAttribute("viewBox", "0 0 24 24");
  svg.setAttribute("fill", "none");
  svg.setAttribute("stroke", "currentColor");
  svg.setAttribute("stroke-width", "1.6");
  svg.setAttribute("stroke-linecap", "round");
  svg.setAttribute("stroke-linejoin", "round");
  if (id === 9) {
    svg.setAttribute("fill", "currentColor");
    svg.setAttribute("stroke", "none");
    const keys = document.createElementNS("http://www.w3.org/2000/svg", "path");
    keys.setAttribute("fill-rule", "evenodd");
    keys.setAttribute("d", "M2.4 8.2H21.6V17.8H2.4V8.2zM5.1 8.2v6.4h1.15V8.2H5.1zm3.15 0v6.4h1.15V8.2H8.25zm4.55 0v6.4h1.15V8.2h-1.15zm3.15 0v6.4H17.1V8.2h-1.15z");
    svg.append(keys);
    return svg;
  } else if (id === 10 || id === 12) {
    svg.setAttribute("fill", "currentColor");
    svg.setAttribute("stroke", "none");
    const body = document.createElementNS("http://www.w3.org/2000/svg", "path");
    body.setAttribute("fill-rule", "evenodd");
    body.setAttribute("d", id === 10 ? UKULELE_BODY : CAVACO_BODY);
    const bar = document.createElementNS("http://www.w3.org/2000/svg", "path");
    bar.setAttribute("d", id === 10 ? UKULELE_BAR : CAVACO_BAR);
    svg.append(body, bar);
    return svg;
  }
  return svg;
}

function isMobile(): boolean {
  return isMobileViewport();
}

function updateMobileChrome(route: string) {
  const toolbar = document.querySelector<HTMLElement>("#toolbar");
  toolbar?.replaceChildren();
  document.querySelector(".spotlight-scrim")?.remove();
  document.querySelector(".help-scrim")?.remove();
  const reading = route.startsWith("song/");
  const head = route.split("/")[0] ?? "";
  if (!reading) mobileTab = tabFor(head);
  const shell = document.querySelector(".shell");
  shell?.classList.toggle("tabs-hidden", reading && mobileTabsHidden);
  const tabs = document.querySelector<HTMLElement>("#tabbar");
  if (!tabs) return;
  tabs.replaceChildren();
  const items: [string, IconName, string][] = [
    ["", "house-fill", "Biblioteca"],
    ["artists", "artists", "Artistas"],
    ["tuner", "tuner", "Afinador"],
    ["metronome", "metronome", "Metrônomo"],
    ["settings", "settings", "Configurações"],
  ];
  for (const [path, icon, label] of items) {
    const button = document.createElement("button");
    button.type = "button";
    button.className = "tab";
    button.setAttribute("aria-label", label);
    if (path === mobileTab) button.setAttribute("aria-current", "page");
    const caption = document.createElement("span");
    caption.textContent = label;
    button.append(appIcon(icon), caption);
    button.addEventListener("click", () => {
      if (path === "tuner") metronome.stop();
      navigate(path);
    });
    tabs.append(button);
  }
}

function tabFor(head: string): string {
  if (head === "artists" || head === "tuner" || head === "metronome" || head === "settings") return head;
  return "";
}

function mobileBack(): HTMLElement {
  const row = el("div", "mobile-back");
  row.append(iconButton("back", "Voltar", () => history.back()));
  return row;
}

function onMobilePointerDown(event: PointerEvent) {
  if (!isMobile()) return;
  gestureOrigin = { x: event.clientX, y: event.clientY };
}

function onMobilePointerUp(event: PointerEvent) {
  if (!isMobile() || !gestureOrigin) return;
  const dx = event.clientX - gestureOrigin.x;
  const dy = event.clientY - gestureOrigin.y;
  const startX = gestureOrigin.x;
  gestureOrigin = null;
  if (Math.abs(dx) < 44 || Math.abs(dx) <= Math.abs(dy)) return;
  if (readingSong() && startX > window.innerWidth - 28 && dx < -44 && !controlsOpen) {
    controlsOpen = true;
    dismissControlsTip();
    repaintReader?.();
    return;
  }
  if (startX > 28 || dx < 44) return;
  if (controlsOpen) {
    controlsOpen = false;
    repaintReader?.();
    return;
  }
  const head = location.hash.replace(/^#\/?/, "").split("/")[0] ?? "";
  if (head === "song" || head === "search" || head === "recents" || head === "favorites" || head === "artist" || head === "playlist") {
    history.back();
  }
}

function readerTitle(song: SongDocument, ref: SongRef): HTMLElement {
  const row = el("div", "reader-title");
  const artist = document.createElement("button");
  artist.type = "button";
  artist.textContent = song.artist;
  artist.addEventListener("click", (event) => {
    event.stopPropagation();
    navigate(`artist/${ref.artistId}`);
  });
  const dot = document.createElement("span");
  dot.textContent = "·";
  const title = document.createElement("strong");
  title.textContent = song.title;
  row.append(artist, dot, title);
  return row;
}

function readerOverlays(): HTMLElement {
  const wrap = el("div", "reader-overlays");
  if (autoScroll) {
    const chip = el("div", "reader-chip");
    chip.append(appIcon("down"), document.createTextNode("Auto-scroll"));
    wrap.append(chip);
  }
  if (metronome.running) {
    const dots = el("div", "beat-dots reader-chip");
    renderBeatDots(dots);
    wrap.append(dots);
  }
  return wrap;
}

function refreshReaderOverlays() {
  const current = document.querySelector(".reader-overlays");
  if (!current || !isMobile()) return;
  current.replaceWith(readerOverlays());
}

function readerFab(): HTMLElement {
  const wrap = el("div", "reader-fab");
  wrap.append(glassButton("sliders", "Controles da cifra", () => {
    controlsOpen = true;
    dismissControlsTip();
    repaintReader?.();
  }));
  if (!localStorage.getItem("hasSeenReaderControlsTip")) {
    const tip = document.createElement("button");
    tip.type = "button";
    tip.className = "reader-tip";
    tip.textContent = "Controles: tom, metrônomo, favoritos";
    tip.addEventListener("click", () => {
      dismissControlsTip();
      tip.remove();
    });
    wrap.append(tip);
  }
  return wrap;
}

function dismissControlsTip() {
  localStorage.setItem("hasSeenReaderControlsTip", "1");
  document.querySelector(".reader-tip")?.remove();
}

function drawArtists(outlet: HTMLElement) {
  const stack = el("div", "stack artists-page");
  const title = document.createElement("h1");
  title.className = "library-title";
  title.textContent = "Artistas";
  stack.append(title);
  if (!data.index.artists.length) {
    stack.append(unavailable("artists", "Nenhum artista", "Os artistas das cifras salvas aparecem aqui.", "tall"));
    outlet.append(stack);
    return;
  }
  const names = letters(data.index.artists.map((artist) => artist.name));
  const listHost = el("div");
  const paint = () => {
    const shown = mobileArtistLetter
      ? data.index.artists.filter((artist) => initialLetter(artist.name) === mobileArtistLetter)
      : recentArtists(data, user);
    listHost.replaceChildren(shown.length ? artistRows(shown) : unavailable("artists", "Nenhum artista", "Nenhum artista começa com essa letra.", "mid"));
  };
  stack.append(letterBar(names, mobileArtistLetter, (letter) => {
    mobileArtistLetter = letter;
    draw();
  }, "Recentes", true), listHost);
  outlet.append(stack);
  paint();
}

function drawSearch(outlet: HTMLElement) {
  const stack = el("div", "stack");
  const head = el("div", "mobile-head");
  const title = document.createElement("h1");
  title.className = "library-title";
  title.textContent = "Buscar";
  head.append(iconButton("back", "Voltar", () => history.back()), title);
  const field = el("div", "list-search search-field");
  field.append(svgIcon("search"));
  const input = document.createElement("input");
  input.type = "search";
  input.placeholder = "Músicas, artistas ou link";
  input.setAttribute("aria-label", "Buscar");
  const hits = el("div", "search-hits");
  const clear = iconButton("clear", "Limpar busca", () => {
    input.value = "";
    clear.hidden = true;
    fillMobileSearch(hits, input.value);
    input.focus();
  });
  clear.hidden = true;
  input.addEventListener("input", () => {
    clear.hidden = !input.value;
    fillMobileSearch(hits, input.value);
  });
  field.append(input, clear);
  stack.append(head, field, hits);
  outlet.append(stack);
  queueMicrotask(() => input.focus());
}

function fillMobileSearch(hits: HTMLElement, query: string) {
  hits.replaceChildren();
  const folded = fold(query);
  if (!folded) return;
  const songs = searchSongs(data, query);
  const artists = data.index.artists.filter((artist) => fold(artist.name).includes(folded));
  if (!songs.length && !artists.length) {
    hits.append(p("Nenhum resultado"));
    return;
  }
  if (artists.length || songs.length) {
    const label = el("p", "spot-label");
    label.textContent = "Biblioteca";
    hits.append(label);
  }
  for (const artist of artists) {
    hits.append(libraryRow({
      title: artist.name,
      subtitle: "Artista",
      cover: artist,
      media: true,
      open: () => navigate(`artist/${artist.id}`),
    }));
  }
  for (const song of songs) {
    hits.append(libraryRow({
      title: song.title,
      subtitle: song.artist,
      cover: artistOf(song),
      media: true,
      open: () => openSong(song.id),
    }));
  }
}

function drawSettings(outlet: HTMLElement) {
  const stack = el("div", "stack settings-page");
  const title = document.createElement("h1");
  title.className = "library-title";
  title.textContent = "Configurações";
  stack.append(title);
  stack.append(settingsGroup("Exibição", [
    switchRow("Ocultar diagramas", user.hideDiagrams, () => {
      user.hideDiagrams = !user.hideDiagrams;
      saveUser(user);
      draw();
    }),
    switchRow("Ocultar cifra", user.hideChords, () => {
      user.hideChords = !user.hideChords;
      if (user.hideChords) user.contentMode = "full";
      saveUser(user);
      draw();
    }),
    switchRow("Só acordes", user.contentMode === "chords" && !user.hideChords, () => {
      const on = user.contentMode === "chords" && !user.hideChords;
      user.hideChords = false;
      user.contentMode = on ? "full" : "chords";
      saveUser(user);
      draw();
    }),
    switchRow("Ocultar tablaturas", user.hideTablature, () => {
      user.hideTablature = !user.hideTablature;
      saveUser(user);
      draw();
    }),
    switchRow("Acordes simplificados", user.simplifyChords, () => {
      user.simplifyChords = !user.simplifyChords;
      saveUser(user);
      draw();
    }),
  ]));
  stack.append(settingsGroup("Tela", [
    switchRow("Manter tela ligada", user.keepAwake, () => {
      user.keepAwake = !user.keepAwake;
      saveUser(user);
      void syncWakeLock();
      draw();
    }),
    p("Impede que a tela hiberne enquanto a página estiver em primeiro plano."),
  ]));
  const backup = document.createElement("button");
  backup.type = "button";
  backup.className = "settings-action";
  const backupIcon = el("span", "settings-action-icon");
  backupIcon.append(appIcon("share"));
  backup.append(backupIcon, document.createTextNode("Exportar backup"));
  backup.addEventListener("click", exportBackup);
  stack.append(settingsGroup("Biblioteca", [backup]));
  stack.append(settingsGroup("Ajuda", [
    p("Na cifra, o botão de controles no canto superior direito abre tom, metrônomo e favoritos. A biblioteca desta página é a cópia exportada do Mac."),
  ]));
  outlet.append(stack);
}

function settingsGroup(title: string, rows: HTMLElement[]): HTMLElement {
  const group = el("div", "settings-group");
  const heading = document.createElement("h2");
  heading.textContent = title;
  const box = el("div", "settings-box");
  for (const row of rows) box.append(row);
  group.append(heading, box);
  return group;
}

function exportBackup() {
  const payload = {
    favorites: user.favorites,
    playlists: user.playlists,
    notes: user.notes,
    prefs: user.prefs,
  };
  const blob = new Blob([JSON.stringify(payload, null, 2)], { type: "application/json" });
  const url = URL.createObjectURL(blob);
  const link = document.createElement("a");
  link.href = url;
  link.download = "cifras-backup.json";
  link.click();
  URL.revokeObjectURL(url);
}

function drawMetronomePage(outlet: HTMLElement) {
  const page = el("div", "metro-page");
  const title = document.createElement("h1");
  title.className = "library-title";
  title.textContent = "Metrônomo";
  const bpm = document.createElement("b");
  bpm.className = "bpm-value metro-bpm";
  bpm.textContent = String(user.metronomeBPM);
  const unit = el("span", "muted");
  unit.textContent = "BPM";
  const dots = el("div", "beat-dots");
  renderBeatDots(dots);
  const meter = el("div", "meter");
  const fewer = stepButton("minus", "Menos batidas", () => setBeats(user.metronomeBeats - 1, () => draw()), "xs");
  const more = stepButton("plus", "Mais batidas", () => setBeats(user.metronomeBeats + 1, () => draw()), "xs");
  const signature = document.createElement("b");
  signature.textContent = `${user.metronomeBeats}/4`;
  fewer.disabled = user.metronomeBeats <= 1;
  more.disabled = user.metronomeBeats >= 8;
  meter.append(fewer, signature, more);
  const play = document.createElement("button");
  play.type = "button";
  play.className = "tempo-play metro-play";
  play.addEventListener("click", () => {
    metronome.toggle();
    syncMetronomeView();
  });
  syncTempoPlay(play);
  const controls = el("div", "metro-controls");
  controls.append(meter, play);
  const sliderRow = el("div", "tempo-slider");
  const down = stepButton("minus", "Diminuir BPM", () => setBPM(user.metronomeBPM - 1), "sm");
  const up = stepButton("plus", "Aumentar BPM", () => setBPM(user.metronomeBPM + 1), "sm");
  const slider = trackInput("40", "240", "1", String(user.metronomeBPM));
  slider.classList.add("bpm-slider");
  slider.setAttribute("aria-label", "BPM");
  down.disabled = user.metronomeBPM <= 40;
  up.disabled = user.metronomeBPM >= 240;
  slider.addEventListener("input", () => setBPM(Number(slider.value)));
  sliderRow.append(down, slider, up);
  const tap = document.createElement("button");
  tap.type = "button";
  tap.className = "tap-tempo";
  tap.append(tapGlyph(), document.createTextNode("Tap tempo"));
  tap.addEventListener("click", () => {
    const next = metronome.tap();
    if (next != null) setBPM(next);
  });
  page.append(title, bpm, unit, dots, controls, sliderRow, tap);
  outlet.append(page);
}

const GUITAR_STRINGS = [
  { note: "E", octave: 2, semitone: 4 },
  { note: "A", octave: 2, semitone: 9 },
  { note: "D", octave: 3, semitone: 2 },
  { note: "G", octave: 3, semitone: 7 },
  { note: "B", octave: 3, semitone: 11 },
  { note: "E", octave: 4, semitone: 4 },
];

function drawTuner(outlet: HTMLElement) {
  metronome.stop();
  const page = el("div", "tuner-page");
  const title = document.createElement("h1");
  title.className = "library-title";
  title.textContent = "Afinador";
  const gauge = document.createElementNS("http://www.w3.org/2000/svg", "svg");
  gauge.setAttribute("class", "tuner-gauge");
  gauge.setAttribute("viewBox", "0 0 280 160");
  gauge.innerHTML = `
    <path d="M30 140 A110 110 0 0 1 250 140" fill="none" stroke="rgba(255,255,255,0.12)" stroke-width="10" stroke-linecap="round"/>
    <path d="M118 36 A110 110 0 0 1 162 36" fill="none" stroke="rgba(74,222,128,0.35)" stroke-width="10" stroke-linecap="round"/>
    <line class="tuner-needle" x1="140" y1="140" x2="140" y2="48" stroke="rgba(255,255,255,0.7)" stroke-width="3.5" stroke-linecap="round"/>
    <circle cx="140" cy="140" r="7" fill="rgba(255,255,255,0.7)"/>
    <text x="28" y="156" fill="rgba(255,255,255,0.55)" font-size="16">♭</text>
    <text x="240" y="156" fill="rgba(255,255,255,0.55)" font-size="16">♯</text>
  `;
  const note = document.createElement("b");
  note.className = "tuner-note";
  const status = el("p", "tuner-status");
  const pitch = el("p", "tuner-pitch");
  const hint = el("p", "muted");
  hint.dataset.tunerHint = "true";
  const strings = el("div", "tuner-strings");
  for (const string of GUITAR_STRINGS) {
    const id = `${string.note}${string.octave}`;
    const button = document.createElement("button");
    button.type = "button";
    button.className = "tuner-string";
    button.dataset.string = id;
    button.setAttribute("aria-label", `Corda ${string.note} ${string.octave}`);
    button.innerHTML = `<strong>${string.note}</strong><span>${string.octave}</span>`;
    button.addEventListener("click", () => {
      tunerString = tunerString === id ? null : id;
      paintTuner();
    });
    strings.append(button);
  }
  page.append(title, gauge, note, status, pitch, hint, strings);
  outlet.append(page);
  void tuner.start();
  paintTuner();
}

function paintTuner() {
  const page = document.querySelector<HTMLElement>(".tuner-page");
  if (!page) return;
  const reading = tuner.reading;
  const target = GUITAR_STRINGS.find((string) => `${string.note}${string.octave}` === tunerString);
  const cents = target && reading.frequency != null
    ? centsFrom(reading.frequency, stringFrequency(target.semitone, target.octave))
    : reading.cents;
  const inTune = reading.hasSignal && Math.abs(cents) <= 8;
  const position = reading.hasSignal ? Math.max(-1, Math.min(1, cents / 50)) : 0;
  const note = page.querySelector<HTMLElement>(".tuner-note");
  const status = page.querySelector<HTMLElement>(".tuner-status");
  const pitch = page.querySelector<HTMLElement>(".tuner-pitch");
  const hint = page.querySelector<HTMLElement>("[data-tuner-hint]");
  const needle = page.querySelector<SVGLineElement>(".tuner-needle");
  if (note) {
    note.textContent = reading.noteName;
    note.classList.toggle("in-tune", inTune);
    note.classList.toggle("heard", reading.hasSignal);
  }
  if (status) {
    status.textContent = tuner.permissionDenied
      ? tuner.errorMessage
      : !tuner.running
        ? "Iniciando microfone"
        : !reading.hasSignal
          ? "Toque uma corda"
          : inTune
            ? "No tom"
            : cents < 0
              ? "Aumente a frequência"
              : "Diminua a frequência";
    status.classList.toggle("in-tune", inTune);
  }
  if (pitch) {
    pitch.textContent = reading.hasSignal && reading.frequency != null && reading.octave != null
      ? `${reading.noteName}${reading.octave}  ·  ${reading.frequency.toFixed(1)} Hz`
      : "— Hz";
  }
  if (hint) hint.textContent = target ? `Alvo ${target.note}${target.octave}` : "Toque uma corda para fixar o alvo";
  if (needle) {
    const angle = (-90 + position * 90) * (Math.PI / 180);
    needle.setAttribute("x2", String(140 + Math.cos(angle) * 92));
    needle.setAttribute("y2", String(140 + Math.sin(angle) * 92));
    needle.setAttribute("stroke", inTune ? "#4ade80" : reading.hasSignal ? "rgba(255,255,255,0.85)" : "rgba(255,255,255,0.35)");
  }
  for (const button of page.querySelectorAll<HTMLButtonElement>(".tuner-string")) {
    const id = button.dataset.string ?? "";
    const string = GUITAR_STRINGS.find((item) => `${item.note}${item.octave}` === id);
    const selected = tunerString === id;
    const matches = !tunerString && reading.hasSignal && reading.noteName === string?.note && reading.octave === string?.octave;
    const close = Boolean(selected && string && reading.frequency != null && Math.abs(centsFrom(reading.frequency, stringFrequency(string.semitone, string.octave))) <= 8);
    button.classList.toggle("on", selected || matches || close);
    button.classList.toggle("target", selected && !close);
  }
}

