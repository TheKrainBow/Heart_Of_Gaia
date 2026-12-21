// The launcher's manifest (launcher/Update.hpp; run by ci/check.sh): parsing, unsafe paths refused,
// and which files an update downloads or removes.
#include "Update.hpp"
#include <cassert>
#include <iostream>
#include <set>

static const std::string H1(64, 'a'), H2(64, 'b');

int main()
{
	using namespace update;
	// Paths from the network stay inside the game folder.
	for (const char *ok : {"gaia.exe", "gaia.pck", "textures/a b-c_d.png"}) assert(safePath(ok));
	for (const char *bad : {"", "/etc/x", "../x", "a/../../x", "a//b", "./a", "a/", "C:/x", "C:x", "a\\b", "a/.", "x.", "x ", "%APPDATA%/x"})
		assert(!safePath(bad));

	Manifest m;
	assert(parse("version 3\r\nfile " + H1 + " 10 gaia.exe\r\nfile " + H2 + " 0 textures/a b.png\r\n", m));
	assert(m.version == 3 && m.files.size() == 2 && m.files.at("textures/a b.png").size == 0);
	Manifest again;
	assert(parse(write(m), again) && again.files == m.files && again.version == 3);
	// Anything unexpected refuses the whole manifest.
	assert(!parse("file " + H1 + " 1 a\n", m));                                   // no version
	assert(!parse("version 1\nfile " + H1 + " 1 ../a\n", m));                      // escapes the folder
	assert(!parse("version 1\nfile " + H1.substr(1) + " 1 a\n", m));               // short hash
	assert(!parse("version 1\nfile " + std::string(64, 'A') + " 1 a\n", m));       // uppercase hash
	assert(!parse("version 1\nfile " + H1 + " -1 a\n", m));                        // size
	assert(!parse("version 1\nfile " + H1 + " 1 a\nfile " + H2 + " 2 A\n", m));    // same file on Windows
	assert(!parse("version 1\nrm everything\n", m));
	assert(!parse("version 1\nversion 2\n", m));

	// Plan: new and changed files, a missing or truncated one; removed ones.
	Manifest installed, latest;
	assert(parse("version 1\nfile " + H1 + " 5 same\nfile " + H1 + " 5 changed\nfile " + H1 + " 5 gone\nfile " + H1 + " 5 deleted-by-player\n", installed));
	assert(parse("version 2\nfile " + H1 + " 5 same\nfile " + H2 + " 5 changed\nfile " + H1 + " 5 new\nfile " + H1 + " 5 deleted-by-player\n", latest));
	const Plan p = plan(installed, latest, [](const std::string &path, uint64_t) { return path != "deleted-by-player"; });
	assert((std::set<std::string>(p.download.begin(), p.download.end()) == std::set<std::string>{"changed", "new", "deleted-by-player"}));
	assert(p.remove == std::vector<std::string>{"gone"});
	// First run: everything.
	assert(plan(Manifest(), latest, [](const std::string &, uint64_t) { return true; }).download.size() == 4);

	// Versions: X.Y.Z, ordered part by part.
	Version v, w;
	assert(parseVersion("1.4.12", v) && v.part[0] == 1 && v.part[1] == 4 && v.part[2] == 12);
	for (const char *bad : {"", "1.4", "v1.4.0", "1.4.x", "1..0", "1.4.0/..", "1.4.-1", "1.4.12345", "1.4.0.1", "1.4.0 "}) assert(!parseVersion(bad, w));
	assert(parseVersion("1.10.0", w) && w.newerThan(v) && !v.newerThan(w) && !v.newerThan(v));
	assert(parseVersion("2.0.0", w) && w.newerThan(v));
	std::vector<Version> list;
	assert(parseVersions("1.0.0 2026-12-20\r\n1.1.0 2026-12-21\n", list) && list.size() == 2 && list[1].name == "1.1.0" && list[1].date == "2026-12-21");
	assert(!parseVersions("1.0.0\n", list) && !parseVersions("../x 2026-12-09\n", list) && !parseVersions("1.0.0 <script>\n", list));

	std::cout << "launcher update: all checks passed\n";
	return 0;
}
