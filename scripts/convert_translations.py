#!/usr/bin/env python3
from __future__ import annotations

import argparse
import logging
import re
import sys
from pathlib import Path
from typing import TextIO

logging.basicConfig(
    level=logging.INFO,
    format="%(asctime)s %(levelname)-5s %(message)s",
    datefmt="%Y-%m-%d %H:%M:%S",
)

try:
    from lxml import etree
except:
    logging.error(
        "It seems lxml dependency is not installed, to install run: pip install lxml"
    )
    sys.exit(1)


def get_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        description="Delta Chat Android->iOS translations converter"
    )
    parser.add_argument(
        "input",
        help="one or more paths to XML translations files to process",
        nargs="+",
        type=Path,
    )
    parser.add_argument(
        "output", help="the output folder of the generated files", type=Path
    )
    return parser


def generate_stringsdict(plurals: list, xml: TextIO) -> None:
    xml.write('<?xml version="1.0" encoding="UTF-8"?>\n')
    xml.write(
        '<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">\n'
    )
    xml.write('<plist version="1.0">\n')
    xml.write("<dict>\n")
    for elem in plurals:
        key = elem.attrib["name"]
        xml.write(f"\t<key>{key}</key>\n")
        xml.write("\t<dict>\n")
        xml.write("\t\t<key>NSStringLocalizedFormatKey</key>\n")
        count_arg = "%2$" if "%2$d" in "".join(item.text or "" for item in elem) else "%"
        xml.write(f"\t\t<string>{count_arg}#@localized_format_key@</string>\n")
        xml.write("\t\t<key>localized_format_key</key>\n")
        xml.write("\t\t<dict>\n")
        xml.write("\t\t\t<key>NSStringFormatSpecTypeKey</key>\n")
        xml.write("\t\t\t<string>NSStringPluralRuleType</string>\n")
        xml.write("\t\t\t<key>NSStringFormatValueTypeKey</key>\n")
        xml.write("\t\t\t<string>d</string>\n")
        for quantity in ["zero", "one", "two", "few", "many", "other"]:
            item = elem.find(f'item[@quantity="{quantity}"]')
            if item is not None:
                text = normalize_plurals_text(item.text)
                xml.write(f"\t\t\t<key>{quantity}</key>\n")
                xml.write(f"\t\t\t<string>{text}</string>\n")
        xml.write("\t\t</dict>\n")
        xml.write("\t</dict>\n")
    xml.write("</dict>\n")
    xml.write("</plist>\n")


def normalize_text(original: str) -> str:
    text = re.sub(r"[ \t]*[\r\n]+[ \t]*", " ", original) # real newlines -> space
    if text != original:
        logging.warning(f"Superfluous lineend detected: {original}")

    text = re.sub(r"([^\\])(\")", r"\1\\\2", text)  # escape double quotes
    text = text.replace("&quot;", r"\"")
    text = text.replace("&lt;", "<")
    text = text.replace("&gt;", ">")
    text = text.replace("&amp;", "&")
    text = text.replace("$s", "$@")
    return text.replace("%s", "%1$@")

def normalize_plurals_text(original: str) -> str:
    text = re.sub(r"[ \t]*[\r\n]+[ \t]*", " ", original) # real newlines -> space
    if text != original:
        logging.warning(f"Superfluous plurals lineend detected: {original}")

    # plurals is in an html context, no need for entitiy conversion
    text = text.replace("$s", "$@")
    text = text.replace("%1$d", "%d") # "d" hard-referenced as <key>NSStringFormatValueTypeKey</key><string>d</string>
    return text.replace("%s", "%2$@") # non-indexed string is the second parameter

PLACEHOLDER = re.compile(r"%(?:(\d+)\$)?([sd])")


def placeholders(text: str | None, plural: bool) -> set[str]:
    # non-indexed "%s" is the second parameter in plurals, see normalize_plurals_text()
    return {
        f"{m[1] or (2 if plural and m[2] == 's' else 1)}${m[2]}"
        for m in PLACEHOLDER.finditer((text or "").replace("%%", ""))
    }


def element_placeholders(element) -> set[str]:
    if element.tag == "plurals":
        return set().union(*(placeholders(item.text, True) for item in element))
    return placeholders(element.text, False)


def load_source_placeholders(path: Path) -> dict[str, set[str]]:
    # translations are at <dir>/<lang>/strings.xml, the english source at <dir>/en/strings.xml
    source = path.parent.parent / "en" / path.name
    if not source.exists() or source.resolve() == path.resolve():
        return {}
    return {
        element.attrib["name"]: element_placeholders(element)
        for element in etree.parse(source).getroot()
        if element.tag in ("string", "plurals")
    }


def has_placeholder_mismatch(element, source: dict[str, set[str]]) -> bool:
    name = element.attrib["name"]
    found = element_placeholders(element)
    expected = source.get(name, found)
    if found != expected:
        logging.warning(f"Skipping {name!r}, placeholders {sorted(found)} do not match english {sorted(expected)}, english will be used")
    return found != expected


def get_resources(paths: list[Path]):
    for path in paths:
        resources = etree.parse(path).getroot()
        strings = len(resources.findall("string"))
        plurals = len(resources.findall("plurals"))
        logging.info(f"Processing {str(path)!r}: {strings} strings, {plurals} plurals")
        for element in resources:
            yield path, element


def main() -> None:
    args = get_parser().parse_args()
    args.output.mkdir(parents=True, exist_ok=True)
    localizable = args.output / "Localizable.strings"
    infoplist = args.output / "InfoPlist.strings"
    plurals = []
    plurals_keys: dict[str, str] = {}
    strings_keys: dict[str, str] = {}
    source = load_source_placeholders(args.input[0])

    with localizable.open("w") as loc, infoplist.open("w") as inf:
        for path, element in get_resources(args.input):
            if element.tag is etree.Comment:
                for line in element.text.strip().split("\n"):
                    loc.write(f"// {line}\n")
            elif element.tag in ("string", "plurals") and has_placeholder_mismatch(element, source):
                continue
            elif element.tag == "string":
                name = element.attrib["name"]
                if name in strings_keys:
                    logging.error(
                        f'On file {path}: <string name="{name}"> found but an element with the same name was already added from file {strings_keys[name]}'
                    )
                    sys.exit(1)
                strings_keys[name] = path
                text = normalize_text(element.text)

                if text.count("%1$@") > 1:
                    msg = "Placeholder mismatch. A source file contained "
                    if element.text.count("%s") > 1:
                        msg += "more than one '%s'"
                    elif element.text.count("%1$@") > 1:
                        msg += "more than one '%1$@'"
                    else:
                        msg += "'%s' and '%1$s'"
                    msg += (
                        " in the same resource which we are not willing to fix automatically."
                        f" Please fix the input source on tranisfex first! context:\n{element.text!r}"
                    )
                    logging.error(msg)

                if name.startswith("InfoPlist_"):
                    name = name.removeprefix("InfoPlist_")
                    inf.write(f"""{name} = "{text}";\n""")
                else:
                    loc.write(f""""{name}" = "{text}";\n""")
            elif element.tag == "plurals":
                name = element.attrib["name"]
                if name in plurals_keys:
                    logging.error(
                        f'On file {path}: <plurals name="{name}"> found but an element with the same name was already added from file {plurals_keys[name]}'
                    )
                    sys.exit(1)
                plurals_keys[name] = path
                plurals.append(element)
            else:
                logging.warning("Unexpected element was ignored: %s", element)

        with (args.output / "Localizable.stringsdict").open("w") as strdict:
            generate_stringsdict(plurals or [], strdict)


if __name__ == "__main__":
    main()
