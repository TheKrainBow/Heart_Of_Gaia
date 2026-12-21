// heart_of_gaia-launcher.exe: lists the published versions (launcher/publish-update.sh),
// installs the chosen one and starts it. Windows only (WinHTTP, CNG, GDI); the
// manifest and version logic is in Update.hpp. Adapted from ft_vox's launcher
// (github.com/TheKrainBow/ft_vox, launcher/launcher.cpp): no snapshots, the look of
// the game's main menu.
//
// Everything lives in %APPDATA%\.heart_of_gaia, so the launcher runs from anywhere:
//   versions\<x.y.z>\  one folder per installed version (installed.txt lists its files)
//   settings.cfg, logs\  the game's own: project.godot points user:// here
//                      (application/config/custom_user_dir_name), shared by every version
//   launcher.cfg       optional `url=<base url>` (default https://gaia.maagosti.fr/)
//   heart_of_gaia-launcher.exe  the installed launcher: a downloaded one copies itself
//                      here on its first run, adds Start Menu and Desktop shortcuts and
//                      a Settings > Apps entry (uninstall: --uninstall), then starts this copy.
// Only files a version's manifest lists are ever written or deleted, inside that
// version's folder. The installed launcher updates itself when launcher.txt (the
// published launcher's sha256) names another file.
#include "Update.hpp"
#include <windows.h>
#include <windowsx.h>
#include <bcrypt.h>
#include <shellapi.h>
#include <shlobj.h>
#include <winhttp.h>
#include <algorithm>
#include <fstream>
#include <functional>
#include <memory>
#include <mutex>
#include <thread>

namespace {

constexpr const char *DEFAULT_URL = "https://gaia.maagosti.fr/";
constexpr const char *INSTALLED_MANIFEST = "installed.txt";
constexpr const char *LAUNCHER = "heart_of_gaia-launcher.exe"; // installed and published name
constexpr const wchar_t *GAME = L"gaia.exe", *GAME_LOG = L"gaia.console.exe";
constexpr const wchar_t *APP = L"Heart of Ga\u00efa";
constexpr int WIDTH = 1000, HEIGHT = 520;
enum { WM_REFRESH = WM_APP, WM_STARTED };

HWND window;
HINSTANCE instance;
std::wstring home;      // %APPDATA%\.heart_of_gaia\ (trailing backslash)
std::wstring exeFolder; // the launcher's folder
std::wstring selfPath;  // this exe

// What the window shows; the worker threads change it under `mutex`.
struct Row {
	update::Version version;
	bool published = false, installed = false;
};
std::mutex mutex;
std::vector<Row> rows; // newest first
std::string serverVersion; // the official server's, from server.txt; empty: unknown
bool online = false, busy = true;
bool keepOpen = false; // after Play; keepOpen= in launcher.cfg
std::wstring status = L"Recherche des versions...";
float progress = -1.0f; // 0..1 while downloading
int selected = -1, scroll = 0;
// The selected version's notes (versions/<v>.md, from CHANGELOG.md), shown in place of the list.
bool showNotes = false;
std::string notesFor;           // the version they belong to
std::wstring notes;             // "Chargement...", the notes, or why there are none
int notesScroll = 0, notesHeight = 0; // pixels

std::wstring widen(const std::string &s) { return std::wstring(s.begin(), s.end()); } // ASCII only (safePath, parseVersion)

std::wstring fromUtf8(const std::string &s)
{
	const int n = MultiByteToWideChar(CP_UTF8, 0, s.data(), int(s.size()), nullptr, 0);
	std::wstring w(size_t(std::max(n, 0)), L'\0');
	if (n > 0) MultiByteToWideChar(CP_UTF8, 0, s.data(), int(s.size()), w.data(), n);
	return w;
}

void refresh() { PostMessageW(window, WM_REFRESH, 0, 0); }
void setStatus(const std::wstring &text, float p = -1.0f)
{
	{
		std::lock_guard<std::mutex> lock(mutex);
		status = text;
		progress = p;
	}
	refresh();
}

std::string readFile(const std::wstring &path)
{
	std::ifstream in(path.c_str(), std::ios::binary);
	return std::string(std::istreambuf_iterator<char>(in), {});
}

bool exists(const std::wstring &path) { return GetFileAttributesW(path.c_str()) != INVALID_FILE_ATTRIBUTES; }

std::wstring versionFolder(const std::string &name) { return home + L"versions\\" + widen(name) + L"\\"; }

// Whether a version can start from its folder as it is.
bool installedIn(const std::wstring &folder) { return exists(folder + widen(INSTALLED_MANIFEST)) && exists(folder + GAME); }

std::string baseUrl()
{
	std::istringstream in(readFile(home + L"launcher.cfg") + "\n" + readFile(exeFolder + L"launcher.cfg"));
	std::string url = DEFAULT_URL;
	for (std::string line; std::getline(in, line);) {
		if (!line.empty() && line.back() == '\r') line.pop_back();
		if (line.rfind("url=", 0) == 0) { url = line.substr(4); break; } // home's first
	}
	if (url.empty() || url.back() != '/') url += '/';
	return url;
}

struct InternetHandle {
	void operator()(HINTERNET h) const { if (h) WinHttpCloseHandle(h); }
};
using Internet = std::unique_ptr<void, InternetHandle>;

// GET `url`; each received piece goes to `sink`, which returns false to stop.
bool httpGet(const std::string &url, const std::function<bool(const char *, size_t)> &sink, std::string &error)
{
	const std::wstring wurl = widen(url);
	wchar_t host[256], path[2048];
	URL_COMPONENTS u{};
	u.dwStructSize = sizeof(u);
	u.lpszHostName = host; u.dwHostNameLength = 256;
	u.lpszUrlPath = path; u.dwUrlPathLength = 2048;
	if (!WinHttpCrackUrl(wurl.c_str(), 0, 0, &u)) { error = "adresse invalide " + url; return false; }
	Internet session(WinHttpOpen(L"heart_of_gaia-launcher", WINHTTP_ACCESS_TYPE_DEFAULT_PROXY, WINHTTP_NO_PROXY_NAME, WINHTTP_NO_PROXY_BYPASS, 0));
	Internet connection(session ? WinHttpConnect(session.get(), host, u.nPort, 0) : nullptr);
	Internet request(connection ? WinHttpOpenRequest(connection.get(), L"GET", path, nullptr, WINHTTP_NO_REFERER,
		WINHTTP_DEFAULT_ACCEPT_TYPES, u.nScheme == INTERNET_SCHEME_HTTPS ? WINHTTP_FLAG_SECURE : 0) : nullptr);
	if (!request || !WinHttpSendRequest(request.get(), WINHTTP_NO_ADDITIONAL_HEADERS, 0, WINHTTP_NO_REQUEST_DATA, 0, 0, 0)
		|| !WinHttpReceiveResponse(request.get(), nullptr)) {
		error = "impossible de joindre " + url + " (erreur " + std::to_string(GetLastError()) + ")";
		return false;
	}
	DWORD code = 0, size = sizeof(code);
	WinHttpQueryHeaders(request.get(), WINHTTP_QUERY_STATUS_CODE | WINHTTP_QUERY_FLAG_NUMBER, WINHTTP_HEADER_NAME_BY_INDEX, &code, &size, WINHTTP_NO_HEADER_INDEX);
	if (code != 200) { error = url + " a r\xc3\xa9pondu " + std::to_string(code); return false; }
	std::vector<char> buffer(1 << 16);
	for (;;) {
		DWORD read = 0;
		if (!WinHttpReadData(request.get(), buffer.data(), DWORD(buffer.size()), &read)) { error = "t\xc3\xa9l\xc3\xa9" "chargement de " + url + " coup\xc3\xa9"; return false; }
		if (read == 0) return true;
		if (!sink(buffer.data(), read)) { error = "t\xc3\xa9l\xc3\xa9" "chargement de " + url + " arr\xc3\xaat\xc3\xa9"; return false; }
	}
}

// A small text file (index, manifest), at most 1 MB.
bool httpText(const std::string &url, std::string &text, std::string &error)
{
	text.clear();
	return httpGet(url, [&](const char *data, size_t n) { text.append(data, n); return text.size() < (1u << 20); }, error);
}

struct Sha256 {
	BCRYPT_ALG_HANDLE alg = nullptr;
	BCRYPT_HASH_HANDLE hash = nullptr;
	Sha256() {
		if (BCryptOpenAlgorithmProvider(&alg, BCRYPT_SHA256_ALGORITHM, nullptr, 0) >= 0)
			BCryptCreateHash(alg, &hash, nullptr, 0, nullptr, 0, 0);
	}
	~Sha256() {
		if (hash) BCryptDestroyHash(hash);
		if (alg) BCryptCloseAlgorithmProvider(alg, 0);
	}
	void add(const char *data, size_t n) { if (hash) BCryptHashData(hash, PUCHAR(data), ULONG(n), 0); }
	std::string hex() {
		unsigned char out[32] = {};
		if (!hash || BCryptFinishHash(hash, out, 32, 0) < 0) return "";
		static const char digits[] = "0123456789abcdef";
		std::string s;
		for (unsigned char b : out) { s += digits[b >> 4]; s += digits[b & 15]; }
		return s;
	}
};

std::wstring localPath(const std::wstring &folder, const std::string &path)
{
	std::wstring p = folder + widen(path);
	for (wchar_t &c : p) if (c == L'/') c = L'\\';
	return p;
}

void makeFolders(const std::wstring &path, size_t from)
{
	for (size_t i = from; (i = path.find(L'\\', i)) != std::wstring::npos; ++i)
		CreateDirectoryW(path.substr(0, i).c_str(), nullptr);
}

// Downloads files/<hash> next to `path`, checks it, then puts it in place.
// shortcut: a file shared with another installed version (gaia.exe) is downloaded again; copy it locally if downloads get slow.
bool install(const std::string &base, const std::wstring &folder, const std::string &path, const update::File &f,
	const std::function<void(uint64_t)> &onBytes, std::string &error)
{
	const std::wstring dest = localPath(folder, path), part = dest + L".part";
	makeFolders(dest, folder.size());
	HANDLE file = CreateFileW(part.c_str(), GENERIC_WRITE, 0, nullptr, CREATE_ALWAYS, FILE_ATTRIBUTE_NORMAL, nullptr);
	if (file == INVALID_HANDLE_VALUE) { error = "impossible d'\xc3\xa9" "crire " + path; return false; }
	Sha256 sha;
	uint64_t received = 0;
	bool ok = httpGet(base + "files/" + f.hash, [&](const char *data, size_t n) {
		DWORD written = 0;
		received += n;
		onBytes(n);
		sha.add(data, n);
		return received <= f.size && WriteFile(file, data, DWORD(n), &written, nullptr) && written == n;
	}, error);
	CloseHandle(file);
	if (ok && (received != f.size || sha.hex() != f.hash)) { error = path + " est arriv\xc3\xa9 ab\xc3\xa9m\xc3\xa9"; ok = false; }
	if (ok && !MoveFileExW(part.c_str(), dest.c_str(), MOVEFILE_REPLACE_EXISTING | MOVEFILE_WRITE_THROUGH)) {
		const DWORD e = GetLastError();
		error = e == ERROR_ACCESS_DENIED || e == ERROR_SHARING_VIOLATION ? "ferme d'abord le jeu (" + path + " est utilis\xc3\xa9)" : "impossible de remplacer " + path;
		ok = false;
	}
	if (!ok) DeleteFileW(part.c_str());
	return ok;
}

// ---- The launcher as an installed app ----

constexpr const wchar_t *UNINSTALL_KEY = L"Software\\Microsoft\\Windows\\CurrentVersion\\Uninstall\\HeartOfGaia";

std::wstring installedExe() { return home + widen(LAUNCHER); }
bool runningInstalled() { return lstrcmpiW(selfPath.c_str(), installedExe().c_str()) == 0; }

std::wstring shellFolder(int csidl)
{
	wchar_t path[MAX_PATH];
	return SUCCEEDED(SHGetFolderPathW(nullptr, csidl, nullptr, 0, path)) ? std::wstring(path) + L"\\" : L"";
}
std::wstring startMenuLink() { const std::wstring f = shellFolder(CSIDL_PROGRAMS); return f.empty() ? f : f + APP + L".lnk"; }
std::wstring desktopLink() { const std::wstring f = shellFolder(CSIDL_DESKTOPDIRECTORY); return f.empty() ? f : f + APP + L".lnk"; }

bool shortcut(const std::wstring &lnk)
{
	if (lnk.empty()) return false;
	IShellLinkW *link = nullptr;
	if (FAILED(CoCreateInstance(CLSID_ShellLink, nullptr, CLSCTX_INPROC_SERVER, IID_IShellLinkW, reinterpret_cast<void **>(&link))))
		return false;
	link->SetPath(installedExe().c_str());
	link->SetWorkingDirectory(home.c_str());
	link->SetIconLocation(installedExe().c_str(), 0);
	link->SetDescription((std::wstring(L"Lanceur de ") + APP).c_str());
	IPersistFile *file = nullptr;
	const bool ok = SUCCEEDED(link->QueryInterface(IID_IPersistFile, reinterpret_cast<void **>(&file))) && SUCCEEDED(file->Save(lnk.c_str(), TRUE));
	if (file) file->Release();
	link->Release();
	return ok;
}

// Settings > Apps lists the current user's entries without admin rights.
void registerApp()
{
	HKEY key;
	if (RegCreateKeyExW(HKEY_CURRENT_USER, UNINSTALL_KEY, 0, nullptr, 0, KEY_SET_VALUE, nullptr, &key, nullptr) != ERROR_SUCCESS) return;
	auto text = [&](const wchar_t *name, const std::wstring &value) {
		RegSetValueExW(key, name, 0, REG_SZ, reinterpret_cast<const BYTE *>(value.c_str()), DWORD((value.size() + 1) * sizeof(wchar_t)));
	};
	text(L"DisplayName", APP);
	text(L"Publisher", APP);
	text(L"DisplayIcon", installedExe() + L",0");
	text(L"InstallLocation", home);
	text(L"UninstallString", L"\"" + installedExe() + L"\" --uninstall");
	const DWORD one = 1;
	for (const wchar_t *name : {L"NoModify", L"NoRepair"})
		RegSetValueExW(key, name, 0, REG_DWORD, reinterpret_cast<const BYTE *>(&one), sizeof(one));
	RegCloseKey(key);
}

bool startProcess(const std::wstring &exe, const std::wstring &cwd, DWORD flags = 0, std::wstring command = L"")
{
	if (command.empty()) command = L"\"" + exe + L"\"";
	STARTUPINFOW si{};
	si.cb = sizeof(si);
	PROCESS_INFORMATION pi{};
	if (!CreateProcessW(exe.empty() ? nullptr : exe.c_str(), command.data(), nullptr, nullptr, FALSE, flags, nullptr, cwd.c_str(), &si, &pi))
		return false;
	CloseHandle(pi.hThread);
	CloseHandle(pi.hProcess);
	return true;
}

// A downloaded launcher: copies itself into .heart_of_gaia, adds the shortcuts and the
// Apps entry, starts that copy and quits (true). The installed one goes on (false).
bool installIfNeeded()
{
	if (runningInstalled()) { registerApp(); return false; } // keeps the entry if it was removed by hand
	CreateDirectoryW(home.c_str(), nullptr);
	if (!CopyFileW(selfPath.c_str(), installedExe().c_str(), FALSE)) {
		MessageBoxW(nullptr, L"Installation impossible : ferme le lanceur, puis r\u00e9essaie.", APP, MB_OK | MB_ICONERROR);
		return true;
	}
	registerApp();
	shortcut(startMenuLink());
	shortcut(desktopLink());
	if (!startProcess(installedExe(), home))
		MessageBoxW(nullptr, L"Le jeu est install\u00e9, mais son lanceur n'a pas d\u00e9marr\u00e9 : passe par le menu D\u00e9marrer.", APP, MB_OK | MB_ICONWARNING);
	return true;
}

void deleteTree(const std::wstring &path)
{
	std::wstring from = path;
	from.push_back(L'\0');
	SHFILEOPSTRUCTW op{};
	op.wFunc = FO_DELETE;
	op.pFrom = from.c_str();
	op.fFlags = FOF_NO_UI;
	SHFileOperationW(&op);
}

// From Settings > Apps (UninstallString).
void uninstall()
{
	if (MessageBoxW(nullptr, L"D\u00e9sinstaller Heart of Ga\u00efa ? Le lanceur, ses raccourcis et les versions install\u00e9es seront supprim\u00e9s.",
			APP, MB_OKCANCEL | MB_ICONQUESTION) != IDOK)
		return;
	const std::wstring question = L"Supprimer aussi tes r\u00e9glages ?\n\nNon les garde dans " + home + L" pour une prochaine installation.";
	const bool everything = MessageBoxW(nullptr, question.c_str(), APP, MB_YESNO | MB_ICONWARNING | MB_DEFBUTTON2) == IDYES;
	RegDeleteKeyW(HKEY_CURRENT_USER, UNINSTALL_KEY);
	DeleteFileW(startMenuLink().c_str());
	DeleteFileW(desktopLink().c_str());
	deleteTree(home + L"versions");
	// A running exe cannot delete itself: a hidden cmd does it once this one has quit.
	const std::wstring target = everything ? L"rmdir /s /q \"" + home.substr(0, home.size() - 1) + L"\""
		: L"del /q \"" + installedExe() + L"\"";
	startProcess(L"", shellFolder(CSIDL_SYSTEM), CREATE_NO_WINDOW, L"cmd.exe /c ping -n 3 127.0.0.1 >nul & " + target);
}

std::string fileSha256(const std::wstring &path)
{
	const std::string bytes = readFile(path);
	Sha256 sha;
	sha.add(bytes.data(), bytes.size());
	return sha.hex();
}

// Worker, installed launcher only: true when a newer one was put in place and started.
// A running exe can be renamed, not overwritten: this one moves aside to .old.
bool selfUpdate()
{
	const std::wstring old = installedExe() + L".old", next = installedExe() + L".new";
	DeleteFileW(old.c_str()); // left by the last update
	if (!runningInstalled()) return false;
	std::string text, error;
	if (!httpText(baseUrl() + "launcher.txt", text, error)) return false;
	const std::string hash = text.substr(0, 64);
	if (!update::isHash(hash) || hash == fileSha256(selfPath)) return false;
	setStatus(L"Mise \u00e0 jour du lanceur...");
	HANDLE file = CreateFileW(next.c_str(), GENERIC_WRITE, 0, nullptr, CREATE_ALWAYS, FILE_ATTRIBUTE_NORMAL, nullptr);
	if (file == INVALID_HANDLE_VALUE) return false;
	Sha256 sha;
	uint64_t received = 0;
	bool ok = httpGet(baseUrl() + LAUNCHER, [&](const char *data, size_t n) {
		DWORD written = 0;
		sha.add(data, n);
		received += n;
		return received < (64u << 20) && WriteFile(file, data, DWORD(n), &written, nullptr) && written == n;
	}, error);
	CloseHandle(file);
	ok = ok && sha.hex() == hash;
	if (ok && MoveFileExW(selfPath.c_str(), old.c_str(), MOVEFILE_REPLACE_EXISTING)) {
		if (MoveFileExW(next.c_str(), selfPath.c_str(), MOVEFILE_REPLACE_EXISTING) && startProcess(selfPath, home)) {
			PostMessageW(window, WM_STARTED, 0, 0);
			return true;
		}
		MoveFileExW(old.c_str(), selfPath.c_str(), MOVEFILE_REPLACE_EXISTING); // put this one back
	}
	DeleteFileW(next.c_str());
	return false; // not fatal: this launcher still works
}

// Selects the server's version, else the newest one. `mutex` held.
void pickDefault()
{
	selected = rows.empty() ? -1 : 0;
	for (int i = 0; i < int(rows.size()); ++i)
		if (rows[i].version.name == serverVersion) { selected = i; break; }
	scroll = std::max(0, selected - 5);
}

// Worker: the installed versions, then the published ones and the server's.
void loadVersions()
{
	CreateDirectoryW(home.c_str(), nullptr);
	CreateDirectoryW((home + L"versions").c_str(), nullptr);
	if (selfUpdate()) return;
	std::vector<Row> found;
	auto row = [&](const update::Version &v) -> Row & {
		for (Row &r : found) if (r.version.name == v.name) return r;
		found.push_back({v, false, false});
		return found.back();
	};
	WIN32_FIND_DATAW entry;
	HANDLE search = FindFirstFileW((home + L"versions\\*").c_str(), &entry);
	if (search != INVALID_HANDLE_VALUE) {
		do {
			std::wstring wname = entry.cFileName;
			update::Version v;
			if ((entry.dwFileAttributes & FILE_ATTRIBUTE_DIRECTORY) && wname.size() < 16
				&& update::parseVersion(std::string(wname.begin(), wname.end()), v) && installedIn(versionFolder(v.name)))
				row(v).installed = true;
		} while (FindNextFileW(search, &entry));
		FindClose(search);
	}
	const std::string base = baseUrl();
	std::string text, error, server;
	std::vector<update::Version> published;
	const bool reached = httpText(base + "versions.txt", text, error) && update::parseVersions(text, published);
	for (const update::Version &v : published) {
		Row &r = row(v);
		r.version.date = v.date;
		r.published = true;
	}
	update::Version s;
	if (reached && httpText(base + "server.txt", server, error)) {
		while (!server.empty() && (server.back() == '\n' || server.back() == '\r')) server.pop_back();
		if (!server.empty() && server[0] == 'v') server.erase(0, 1); // the deployed tag (gaia-update)
		if (!update::parseVersion(server, s)) server.clear();
	} else
		server.clear();
	std::sort(found.begin(), found.end(), [](const Row &a, const Row &b) { return a.version.newerThan(b.version); });
	std::lock_guard<std::mutex> lock(mutex);
	rows = found;
	serverVersion = server;
	online = reached;
	busy = false;
	pickDefault();
	if (!reached) status = rows.empty() ? L"Serveur de mises \u00e0 jour injoignable, et rien n'est encore install\u00e9."
		: L"Hors ligne : seules les versions install\u00e9es d\u00e9marrent. Ctrl+R r\u00e9essaie.";
	else status = rows.empty() ? L"Aucune version publi\u00e9e pour l'instant." : L"Choisis une version, puis Jouer. Ctrl+R cherche les nouvelles.";
	refresh();
}

// Ctrl+R: fetch the published versions again, as at start. UI thread.
void reloadVersions()
{
	{
		std::lock_guard<std::mutex> lock(mutex);
		if (busy) return; // a download or a load already runs
		busy = true;
		status = L"Recherche des versions...";
	}
	refresh();
	std::thread(loadVersions).detach();
}

// Worker: the notes of version `name`; dropped if another version's were asked meanwhile.
void loadNotes(std::string name)
{
	std::string text, error;
	const std::wstring shown = httpText(baseUrl() + "versions/" + name + ".md", text, error) && !text.empty()
		? fromUtf8(text) : L"Pas de notes pour cette version.";
	std::lock_guard<std::mutex> lock(mutex);
	if (notesFor == name) notes = shown;
	refresh();
}

// launcher.cfg in .heart_of_gaia: its lines, <key>= replaced. UI thread.
void saveOption(const std::string &key, bool on)
{
	std::istringstream in(readFile(home + L"launcher.cfg"));
	std::string out;
	for (std::string line; std::getline(in, line);)
		if (line.rfind(key + "=", 0) != 0) out += line + "\n";
	std::ofstream((home + L"launcher.cfg").c_str(), std::ios::binary) << out << key << "=" << (on ? 1 : 0) << "\n";
}

// Worker: brings version `row` up to its manifest (installing it if needed), then starts it.
void play(Row row, bool withLog)
{
	const std::string name = row.version.name;
	const std::wstring folder = versionFolder(name), installedFile = folder + widen(INSTALLED_MANIFEST);
	const std::string base = baseUrl();
	update::Manifest installed, wanted;
	if (!update::parse(readFile(installedFile), installed)) installed = update::Manifest();
	std::string text, error;
	setStatus(L"V\u00e9rification de " + widen(name) + L"...");
	bool ok = true;
	if (row.published && httpText(base + "versions/" + name + ".txt", text, error) && update::parse(text, wanted)) {
		for (const auto &entry : wanted.files) {
			std::string lower = entry.first;
			for (char &c : lower) c = char(std::tolower((unsigned char)c));
			if (lower == INSTALLED_MANIFEST) { ok = false; error = "le manifeste de " + name + " contient installed.txt"; }
		}
		CreateDirectoryW(folder.c_str(), nullptr);
		const update::Plan plan = ok ? update::plan(installed, wanted, [&](const std::string &path, uint64_t size) {
			WIN32_FILE_ATTRIBUTE_DATA d;
			return GetFileAttributesExW(localPath(folder, path).c_str(), GetFileExInfoStandard, &d)
				&& (uint64_t(d.nFileSizeHigh) << 32 | d.nFileSizeLow) == size;
		}) : update::Plan();
		uint64_t total = 0, received = 0;
		for (const std::string &path : plan.download) total += wanted.files.at(path).size;
		size_t done = 0;
		for (const std::string &path : plan.download) {
			const std::wstring label = L"T\u00e9l\u00e9chargement de " + widen(name) + L" : " + std::to_wstring(++done) + L"/"
				+ std::to_wstring(plan.download.size()) + L"  " + widen(path);
			setStatus(label, total ? float(received) / float(total) : 0.0f);
			const update::File &f = wanted.files.at(path);
			if (!install(base, folder, path, f, [&](uint64_t n) {
					received += n;
					std::lock_guard<std::mutex> lock(mutex);
					progress = total ? float(received) / float(total) : 0.0f;
					refresh();
				}, error)) { ok = false; break; }
			installed.files[path] = f;
		}
		if (ok) {
			for (const std::string &path : plan.remove) {
				DeleteFileW(localPath(folder, path).c_str());
				installed.files.erase(path);
			}
			installed.version = wanted.version;
		}
		// What is on disk now, also after a failure: the next try fetches only the rest.
		std::ofstream(installedFile.c_str(), std::ios::binary) << update::write(installed);
	} else if (!row.installed) {
		ok = false;
		if (error.empty()) error = "le manifeste de " + name + " est illisible";
	}
	// Offline, or the server lost that version: an installed one still starts as it is.
	if (ok || (row.installed && exists(folder + GAME))) {
		setStatus(L"D\u00e9marrage de " + widen(name) + L"...");
		if (startProcess(folder + (withLog ? GAME_LOG : GAME), folder)) {
			bool stay;
			{
				std::lock_guard<std::mutex> lock(mutex);
				stay = keepOpen;
				busy = false;
				for (Row &r : rows) if (r.version.name == name) r.installed = true;
			}
			if (stay) setStatus(widen(name) + L" a d\u00e9marr\u00e9.");
			else PostMessageW(window, WM_STARTED, 0, 0);
			return;
		}
		error = "impossible de lancer " + std::string(withLog ? "gaia.console.exe" : "gaia.exe");
	}
	{
		std::lock_guard<std::mutex> lock(mutex);
		busy = false;
		for (Row &r : rows) if (r.version.name == name) r.installed = installedIn(folder);
	}
	setStatus(L"\u00c9chec : " + fromUtf8(error));
}

// ---- Drawing: the game's main menu (scripts/ui/main_menu.gd): the village at dusk,
// a cream serif title, dark translucent cards with amber edges ----

constexpr COLORREF CREAM = RGB(250, 235, 194), SUBTITLE = RGB(209, 204, 179), ACCENT = RGB(255, 184, 89),
	CARD = RGB(15, 18, 15), EDGE = RGB(135, 101, 52), TEXT = RGB(240, 240, 235), MUTED = RGB(170, 170, 160);

struct Look {
	HBITMAP background;
	HFONT title, subtitle, text, bold, small;
} look;

// A rectangle of `c` over what is drawn, `alpha` 0..255.
void veil(HDC dc, RECT r, COLORREF c, BYTE alpha)
{
	BITMAPINFO info{};
	info.bmiHeader = {sizeof(BITMAPINFOHEADER), 1, 1, 1, 32, BI_RGB, 0, 0, 0, 0, 0};
	void *bits = nullptr;
	HBITMAP pixel = CreateDIBSection(dc, &info, DIB_RGB_COLORS, &bits, nullptr, 0);
	if (!pixel) return;
	*static_cast<DWORD *>(bits) = DWORD(GetBValue(c)) | DWORD(GetGValue(c)) << 8 | DWORD(GetRValue(c)) << 16;
	HDC source = CreateCompatibleDC(dc);
	HGDIOBJ old = SelectObject(source, pixel);
	AlphaBlend(dc, r.left, r.top, r.right - r.left, r.bottom - r.top, source, 0, 0, 1, 1, {AC_SRC_OVER, 0, alpha, 0});
	SelectObject(source, old);
	DeleteDC(source);
	DeleteObject(pixel);
}

void frame(HDC dc, RECT r, COLORREF c, int width = 1)
{
	HBRUSH b = CreateSolidBrush(c);
	for (int i = 0; i < width; ++i) {
		FrameRect(dc, &r, b);
		InflateRect(&r, -1, -1);
	}
	DeleteObject(b);
}

// A dark card, as the game's panels (settings_panel.gd card_style).
void card(HDC dc, RECT r, BYTE alpha = 200, COLORREF edge = EDGE)
{
	veil(dc, r, CARD, alpha);
	frame(dc, r, edge);
}

// Text with a soft dark shadow.
void text(HDC dc, const std::wstring &s, RECT r, COLORREF c, HFONT font, UINT align = DT_LEFT)
{
	SelectObject(dc, font);
	RECT shadow = r;
	OffsetRect(&shadow, 1, 1);
	SetTextColor(dc, RGB(5, 6, 4));
	DrawTextW(dc, s.c_str(), -1, &shadow, align | DT_SINGLELINE | DT_VCENTER | DT_END_ELLIPSIS | DT_NOPREFIX);
	SetTextColor(dc, c);
	DrawTextW(dc, s.c_str(), -1, &r, align | DT_SINGLELINE | DT_VCENTER | DT_END_ELLIPSIS | DT_NOPREFIX);
}

// The title as the menu draws it: cream, a dark outline, spaced letters.
void title(HDC dc, const std::wstring &s, int x, int y, HFONT font, COLORREF c, int outline, int spacing)
{
	SelectObject(dc, font);
	SetTextCharacterExtra(dc, spacing);
	SetTextColor(dc, RGB(13, 10, 5));
	for (int dx = -outline; dx <= outline; ++dx)
		for (int dy = -outline; dy <= outline; ++dy)
			if (dx || dy) TextOutW(dc, x + dx, y + dy, s.c_str(), int(s.size()));
	SetTextColor(dc, c);
	TextOutW(dc, x, y, s.c_str(), int(s.size()));
	SetTextCharacterExtra(dc, 0);
}

// Layout.
constexpr RECT LIST{40, 150, 660, 440};
constexpr int ROW_H = 40, VISIBLE_ROWS = (LIST.bottom - LIST.top - 8) / ROW_H;
constexpr RECT PLAY{700, 250, 960, 310}, PLAY_LOG{700, 322, 960, 362}, KEEP_OPEN{700, 376, 960, 400},
	UNINSTALL{700, 406, 960, 440}, CHANGES{700, 150, 960, 190};
POINT mouse{-1, -1};

bool inside(const RECT &r, POINT p) { return p.x >= r.left && p.x < r.right && p.y >= r.top && p.y < r.bottom; }
RECT rowRect(int visibleIndex) { return {LIST.left + 4, LIST.top + 4 + visibleIndex * ROW_H, LIST.right - 4, LIST.top + 4 + (visibleIndex + 1) * ROW_H - 2}; }

// The menu's buttons: dark, left-aligned text, a white edge under the mouse.
void button(HDC dc, RECT r, const std::wstring &label, bool primary, bool enabled)
{
	const bool hover = enabled && inside(r, mouse);
	veil(dc, r, CARD, hover ? 215 : 170);
	if (hover) frame(dc, r, RGB(255, 255, 255), 2);
	else if (primary && enabled) frame(dc, r, ACCENT);
	RECT label_ = r;
	label_.left += 14;
	text(dc, label, label_, !enabled ? RGB(110, 110, 105) : primary ? ACCENT : TEXT, primary ? look.bold : look.text);
}

void checkbox(HDC dc, RECT r, const std::wstring &label, bool on)
{
	RECT box{r.left, r.top + 3, r.left + 18, r.top + 21};
	veil(dc, box, CARD, 220);
	frame(dc, box, inside(r, mouse) ? RGB(255, 255, 255) : EDGE);
	if (on) {
		RECT tick = box;
		InflateRect(&tick, -5, -5);
		veil(dc, tick, ACCENT, 255);
	}
	text(dc, label, {box.right + 10, r.top, r.right, r.bottom}, TEXT, look.small);
}

// The notes, wrapped, scrolled by notesScroll. A line not starting with a bullet is a heading.
void drawNotes(HDC dc)
{
	const RECT area{LIST.left + 16, LIST.top + 10, LIST.right - 16, LIST.bottom - 10};
	HRGN clip = CreateRectRgn(area.left, area.top, area.right, area.bottom);
	SelectClipRgn(dc, clip);
	int y = area.top - notesScroll;
	std::wistringstream in(notes);
	for (std::wstring line; std::getline(in, line);) {
		if (!line.empty() && line.back() == L'\r') line.pop_back();
		if (line.empty()) { y += 10; continue; }
		const bool heading = line[0] != L'\x2022' && line[0] != L'-';
		SelectObject(dc, heading ? look.bold : look.small);
		RECT r{area.left + (heading ? 0 : 12), y, area.right, y};
		const UINT flags = DT_WORDBREAK | DT_NOPREFIX;
		DrawTextW(dc, line.c_str(), -1, &r, flags | DT_CALCRECT);
		SetTextColor(dc, heading ? ACCENT : TEXT);
		DrawTextW(dc, line.c_str(), -1, &r, flags);
		y = r.bottom + (heading ? 4 : 2);
	}
	notesHeight = y + notesScroll - area.top;
	SelectClipRgn(dc, nullptr);
	DeleteObject(clip);
}

void paint(HDC dc)
{
	std::lock_guard<std::mutex> lock(mutex);
	SetBkMode(dc, TRANSPARENT);
	HDC picture = CreateCompatibleDC(dc);
	HGDIOBJ oldPicture = SelectObject(picture, look.background);
	BitBlt(dc, 0, 0, WIDTH, HEIGHT, picture, 0, 0, SRCCOPY);
	SelectObject(picture, oldPicture);
	DeleteDC(picture);
	title(dc, APP, 40, 14, look.title, CREAM, 2, 2);
	title(dc, L"Jeu de rythme coop\u00e9ratif", 44, 90, look.subtitle, SUBTITLE, 1, 4);

	// What is on this PC: a version not listed here downloads on Play.
	const update::Version *latest = nullptr;
	for (const Row &r : rows) if (r.published) { latest = &r.version; break; }
	if (!online && !busy) text(dc, L"Hors ligne", {600, 40, 960, 64}, MUTED, look.small, DT_RIGHT);
	const bool knowServer = !serverVersion.empty();
	text(dc, knowServer ? L"Le serveur est en version " + widen(serverVersion) : L"Version du serveur inconnue", {560, 64, 960, 88},
		TEXT, look.small, DT_RIGHT);

	// The versions, or the selected one's notes.
	card(dc, LIST);
	text(dc, showNotes ? L"Nouveaut\u00e9s de la version " + fromUtf8(notesFor) : L"Versions", {LIST.left, LIST.top - 32, LIST.right, LIST.top - 6},
		CREAM, look.bold);
	if (showNotes) drawNotes(dc);
	for (int i = 0; !showNotes && i < VISIBLE_ROWS && scroll + i < int(rows.size()); ++i) {
		const Row &row = rows[size_t(scroll + i)];
		RECT r = rowRect(i);
		if (scroll + i == selected) { veil(dc, r, RGB(255, 255, 255), 28); frame(dc, r, RGB(255, 255, 255)); }
		else if (inside(r, mouse)) frame(dc, r, EDGE);
		RECT name = r;
		name.left += 12;
		text(dc, widen(row.version.name), name, RGB(255, 255, 255), look.bold);
		RECT date = r;
		date.left += 100;
		text(dc, widen(row.version.date), date, MUTED, look.small);
		std::wstring tags;
		COLORREF tagColor = ACCENT;
		if (knowServer && row.version.name == serverVersion) tags = L"rejoint le serveur";
		else if (knowServer) { tags = L"ne rejoint pas le serveur"; tagColor = MUTED; }
		tags = (row.installed ? L"install\u00e9e" : L"non t\u00e9l\u00e9charg\u00e9e") + (tags.empty() ? L"" : L"  \x00B7  " + tags);
		if (latest && row.version.name == latest->name) tags = L"derni\u00e8re  \x00B7  " + tags;
		RECT tag = r;
		tag.right -= 12;
		text(dc, tags, tag, tagColor, look.small, DT_RIGHT);
	}
	if (!showNotes && rows.size() > size_t(VISIBLE_ROWS))
		text(dc, std::to_wstring(scroll + 1) + L"-" + std::to_wstring(std::min<int>(scroll + VISIBLE_ROWS, int(rows.size()))) + L" sur "
			+ std::to_wstring(rows.size()) + L"  (molette pour d\u00e9filer)", {LIST.left, LIST.bottom + 2, LIST.right, LIST.bottom + 22}, MUTED, look.small);

	// Play.
	const bool canPlay = !busy && selected >= 0;
	const std::wstring chosen = selected >= 0 ? widen(rows[size_t(selected)].version.name) : L"";
	text(dc, selected >= 0 ? L"Version choisie : " + chosen : L"", {PLAY.left, PLAY.top - 40, PLAY.right, PLAY.top - 8}, CREAM, look.text);
	button(dc, PLAY, selected >= 0 && !rows[size_t(selected)].installed ? L"Installer et jouer" : L"Jouer", true, canPlay);
	button(dc, PLAY_LOG, L"Jouer avec la console", false, canPlay);
	button(dc, UNINSTALL, L"D\u00e9sinstaller cette version", false, canPlay && rows[size_t(selected)].installed);
	button(dc, CHANGES, showNotes ? L"Retour aux versions" : L"Nouveaut\u00e9s", false, showNotes || selected >= 0);
	checkbox(dc, KEEP_OPEN, L"Garder le lanceur ouvert", keepOpen);

	// Status and progress.
	text(dc, status, {40, 466, 960, 488}, TEXT, look.small);
	if (progress >= 0.0f) {
		RECT bar{40, 494, 960, 504};
		veil(dc, bar, CARD, 220);
		RECT done = bar;
		done.right = bar.left + LONG(float(bar.right - bar.left) * std::clamp(progress, 0.0f, 1.0f));
		veil(dc, done, ACCENT, 255);
		frame(dc, bar, EDGE);
	}
}

void startPlay(bool withLog)
{
	Row row;
	{
		std::lock_guard<std::mutex> lock(mutex);
		if (busy || selected < 0) return;
		busy = true;
		row = rows[size_t(selected)];
	}
	std::thread(play, row, withLog).detach();
	InvalidateRect(window, nullptr, FALSE);
}

// Deletes the selected version's folder; Play downloads it again. UI thread.
void uninstallSelected()
{
	std::string name;
	{
		std::lock_guard<std::mutex> lock(mutex);
		if (busy || selected < 0 || !rows[size_t(selected)].installed) return;
		name = rows[size_t(selected)].version.name;
	}
	const std::wstring question = L"D\u00e9sinstaller la version " + widen(name) + L" ? Tes r\u00e9glages restent.";
	if (MessageBoxW(window, question.c_str(), APP, MB_OKCANCEL | MB_ICONQUESTION) != IDOK) return;
	const std::wstring folder = versionFolder(name);
	deleteTree(folder.substr(0, folder.size() - 1)); // without the trailing backslash
	const bool installed = installedIn(folder); // a running game keeps its exe
	{
		std::lock_guard<std::mutex> lock(mutex);
		for (size_t i = 0; i < rows.size(); ++i) {
			if (rows[i].version.name != name) continue;
			rows[i].installed = installed;
			if (!installed && !rows[i].published) { // offline only: nothing left to show
				rows.erase(rows.begin() + long(i));
				selected = std::min(selected, int(rows.size()) - 1);
				scroll = std::max(0, std::min(scroll, int(rows.size()) - VISIBLE_ROWS));
			}
			break;
		}
	}
	setStatus(installed ? L"Impossible de d\u00e9sinstaller " + widen(name) + L" : ferme d'abord le jeu."
		: L"Version " + widen(name) + L" d\u00e9sinstall\u00e9e.");
}

// Shows the selected version's notes, or the list again. UI thread.
void toggleNotes()
{
	std::string name;
	{
		std::lock_guard<std::mutex> lock(mutex);
		if (showNotes) showNotes = false;
		else if (selected >= 0) {
			showNotes = true;
			notesScroll = 0;
			name = notesFor = rows[size_t(selected)].version.name;
			notes = L"Chargement...";
		}
	}
	if (!name.empty()) std::thread(loadNotes, name).detach();
	InvalidateRect(window, nullptr, FALSE);
}

void select(int index)
{
	{
		std::lock_guard<std::mutex> lock(mutex);
		if (busy || rows.empty()) return;
		selected = std::clamp(index, 0, int(rows.size()) - 1);
		scroll = std::clamp(scroll, std::max(0, selected - VISIBLE_ROWS + 1), selected);
	}
	if (showNotes) { // follow the selection
		showNotes = false;
		toggleNotes();
	}
	InvalidateRect(window, nullptr, FALSE);
}

LRESULT CALLBACK windowProc(HWND hwnd, UINT msg, WPARAM wParam, LPARAM lParam)
{
	switch (msg) {
	case WM_ERASEBKGND:
		return 1;
	case WM_PAINT: {
		PAINTSTRUCT ps;
		HDC dc = BeginPaint(hwnd, &ps);
		HDC memory = CreateCompatibleDC(dc);
		HBITMAP canvas = CreateCompatibleBitmap(dc, WIDTH, HEIGHT);
		HGDIOBJ old = SelectObject(memory, canvas);
		paint(memory);
		BitBlt(dc, 0, 0, WIDTH, HEIGHT, memory, 0, 0, SRCCOPY);
		SelectObject(memory, old);
		DeleteObject(canvas);
		DeleteDC(memory);
		EndPaint(hwnd, &ps);
		return 0;
	}
	case WM_MOUSEMOVE:
		mouse = {GET_X_LPARAM(lParam), GET_Y_LPARAM(lParam)};
		InvalidateRect(hwnd, nullptr, FALSE);
		return 0;
	case WM_LBUTTONDOWN:
	case WM_LBUTTONDBLCLK: {
		const POINT p{GET_X_LPARAM(lParam), GET_Y_LPARAM(lParam)};
		if (inside(PLAY, p)) startPlay(false);
		else if (inside(PLAY_LOG, p)) startPlay(true);
		else if (inside(UNINSTALL, p)) uninstallSelected();
		else if (inside(CHANGES, p)) toggleNotes();
		else if (inside(KEEP_OPEN, p)) {
			bool on;
			{
				std::lock_guard<std::mutex> lock(mutex);
				on = keepOpen = !keepOpen;
			}
			saveOption("keepOpen", on);
			InvalidateRect(hwnd, nullptr, FALSE);
		}
		else if (!showNotes)
			for (int i = 0; i < VISIBLE_ROWS; ++i)
				if (inside(rowRect(i), p) && scroll + i < int(rows.size())) {
					select(scroll + i);
					if (msg == WM_LBUTTONDBLCLK) startPlay(false);
				}
		return 0;
	}
	case WM_MOUSEWHEEL: {
		std::lock_guard<std::mutex> lock(mutex);
		const int notches = GET_WHEEL_DELTA_WPARAM(wParam) / WHEEL_DELTA;
		if (showNotes)
			notesScroll = std::clamp(notesScroll - notches * 40, 0, std::max(0, notesHeight - int(LIST.bottom - LIST.top - 20)));
		else
			scroll = std::clamp(scroll - notches, 0, std::max(0, int(rows.size()) - VISIBLE_ROWS));
		InvalidateRect(hwnd, nullptr, FALSE);
		return 0;
	}
	case WM_KEYDOWN:
		if (wParam == VK_UP) select(selected - 1);
		else if (wParam == VK_DOWN) select(selected + 1);
		else if (wParam == VK_RETURN) startPlay(false);
		else if (wParam == 'R' && (GetKeyState(VK_CONTROL) & 0x8000)) reloadVersions();
		return 0;
	case WM_REFRESH:
		InvalidateRect(hwnd, nullptr, FALSE);
		return 0;
	case WM_STARTED:
		DestroyWindow(hwnd);
		return 0;
	case WM_DESTROY:
		PostQuitMessage(0);
		return 0;
	}
	return DefWindowProcW(hwnd, msg, wParam, lParam);
}

HFONT font(int height, int weight, const wchar_t *face)
{
	return CreateFontW(height, 0, 0, 0, weight, 0, 0, 0, DEFAULT_CHARSET, 0, 0, CLEARTYPE_QUALITY, 0, face);
}

}

int WINAPI WinMain(HINSTANCE self, HINSTANCE, LPSTR, int show)
{
	instance = self;
	wchar_t exe[MAX_PATH];
	const DWORD n = GetModuleFileNameW(nullptr, exe, MAX_PATH);
	exeFolder.assign(exe, n);
	exeFolder.erase(exeFolder.find_last_of(L'\\') + 1);
	wchar_t appData[MAX_PATH];
	const DWORD m = GetEnvironmentVariableW(L"APPDATA", appData, MAX_PATH);
	home = (m > 0 && m < MAX_PATH ? std::wstring(appData, m) + L"\\" : exeFolder) + L".heart_of_gaia\\";
	selfPath.assign(exe, n);
	CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);
	int argc = 0;
	LPWSTR *argv = CommandLineToArgvW(GetCommandLineW(), &argc);
	const bool uninstalling = argv && argc > 1 && lstrcmpW(argv[1], L"--uninstall") == 0;
	LocalFree(argv);
	if (uninstalling) { uninstall(); return 0; }
	if (installIfNeeded()) return 0;

	// The menu's title fonts (main_menu.gd TITLE_FONTS): Palatino Linotype ships with Windows.
	look.background = HBITMAP(LoadImageW(instance, MAKEINTRESOURCEW(2), IMAGE_BITMAP, 0, 0, LR_CREATEDIBSECTION)); // launcher.rc
	look.title = font(64, FW_SEMIBOLD, L"Palatino Linotype");
	look.subtitle = font(22, FW_SEMIBOLD, L"Palatino Linotype");
	look.text = font(20, FW_NORMAL, L"Segoe UI");
	look.bold = font(22, FW_SEMIBOLD, L"Segoe UI");
	look.small = font(17, FW_NORMAL, L"Segoe UI");

	WNDCLASSW wc{};
	wc.style = CS_DBLCLKS;
	wc.lpfnWndProc = windowProc;
	wc.hInstance = instance;
	wc.hCursor = LoadCursor(nullptr, IDC_ARROW);
	wc.hIcon = LoadIconW(instance, MAKEINTRESOURCEW(1)); // launcher.rc
	wc.lpszClassName = L"heart_of_gaia_launcher";
	RegisterClassW(&wc);
	const DWORD style = WS_OVERLAPPED | WS_CAPTION | WS_SYSMENU | WS_MINIMIZEBOX;
	RECT size{0, 0, WIDTH, HEIGHT};
	AdjustWindowRect(&size, style, FALSE);
	window = CreateWindowW(wc.lpszClassName, (std::wstring(APP) + L" - lanceur").c_str(), style, CW_USEDEFAULT, CW_USEDEFAULT,
		size.right - size.left, size.bottom - size.top, nullptr, nullptr, instance, nullptr);
	ShowWindow(window, show);
	keepOpen = readFile(home + L"launcher.cfg").find("keepOpen=1") != std::string::npos;
	std::thread(loadVersions).detach();

	MSG msg;
	while (GetMessageW(&msg, nullptr, 0, 0) > 0) {
		TranslateMessage(&msg);
		DispatchMessageW(&msg);
	}
	return 0;
}
