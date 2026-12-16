# deco.py – Original-Objekte aus Syndicate Wars als Stadtdeko (assets/swars_objects/catalog.json, dieselben Stücke wie im
# Editor unter ASSETS). Nur Stücke, die auf dem Boden stehen (elevation ~0, nicht schwebend). engine.decorate verteilt sie.
import json
import os

_ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
_CATALOG = None


def size_of(asset):
	"""Grundfläche (x, z) in Metern laut Katalog."""
	global _CATALOG
	if _CATALOG is None:
		path = os.path.join(_ROOT, "assets", "swars_objects", "catalog.json")
		with open(path, encoding="utf-8") as f:
			_CATALOG = {o["id"]: o for o in json.load(f)["objects"]}
	s = _CATALOG[asset]["size"]
	return (float(s[0]), float(s[2]))


# Denkmäler für die Mitte eines Platzes
MONUMENTS = ["swo_0118", "swo_0447", "swo_1200", "swo_0011", "swo_0017", "swo_0566", "swo_0437"]
# Videowände und Leuchtreklame am Platzrand (Blick zur Mitte)
BILLBOARDS = ["swo_0297", "swo_0841", "swo_0601", "swo_0053", "swo_0015", "swo_0032", "swo_0052", "swo_0201"]
# Kleinzeug für Plätze
SMALL = ["swo_0502", "swo_0503", "swo_0501", "swo_0047", "swo_0091", "swo_0211"]
# Innenhöfe nach Viertel
BY_DISTRICT = {
	"industrie": ["swo_0024", "swo_0626", "swo_0683", "swo_0826", "swo_0136", "swo_0502", "swo_0503", "swo_0031"],
	"slums": ["swo_0230", "swo_0232", "swo_0233", "swo_0031", "swo_0009", "swo_0316", "swo_0502", "swo_0047"],
	"vergnuegen": ["swo_0201", "swo_0032", "swo_0052", "swo_0015", "swo_0025", "swo_0297"],
	"zentrum": ["swo_0082", "swo_0437", "swo_0379", "swo_1281", "swo_0193", "swo_0053"],
	"finanz": ["swo_0082", "swo_0437", "swo_1281", "swo_0193", "swo_0053", "swo_0841"],
	"regierung": ["swo_1200", "swo_1281", "swo_0447", "swo_0082", "swo_0297"],
	"tempel": ["swo_0020", "swo_0098", "swo_0017", "swo_1281", "swo_0566"],
	"wohnen": ["swo_0502", "swo_0503", "swo_0501", "swo_0211", "swo_0082"],
	"sport": ["swo_0053", "swo_0297", "swo_0502", "swo_0211"],
}
