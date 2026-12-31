// Een nagebootste Matter-bridge met vier lampen, of met LAMP_LOS = 1 een losse lamp. Zegt op de gewone uitvoer hoe de lampen staan, telkens er iets verandert.
// Omgeving: LAMP_MAP = waar ze onthoudt wie haar mag bedienen, LAMP_HOUD = 1 om verder te gaan waar ze stopte, zoals na een stroompanne.
import { Endpoint, Environment, ServerNode } from "@matter/main";
import { AggregatorEndpoint } from "@matter/main/endpoints/aggregator";
import { BridgedDeviceBasicInformationServer } from "@matter/main/behaviors/bridged-device-basic-information";
import { ExtendedColorLightDevice } from "@matter/main/devices/extended-color-light";
import { DimmableLightDevice } from "@matter/main/devices/dimmable-light";
import { OnOffPlugInUnitDevice } from "@matter/main/devices/on-off-plug-in-unit";
import { mkdirSync, readFileSync, rmSync, writeFileSync } from "node:fs";
const map = process.env.LAMP_MAP ?? "/tmp/proeflamp", bestand = map + "/stand.json", houd = process.env.LAMP_HOUD === "1", los = process.env.LAMP_LOS === "1"; if (!houd) rmSync(map, { recursive: true, force: true }); mkdirSync(map, { recursive: true });
const stand = houd ? JSON.parse(readFileSync(bestand, "utf8")) : los ? { Proeflamp: { aan: true, sterkte: 150, modus: 2, x: 24939, y: 24701, wit: 250 } } : {
    Links: { aan: true, sterkte: 100, modus: 2, x: 24939, y: 24701, wit: 366 }, Rechts: { aan: false, sterkte: 200, modus: 2, x: 24939, y: 24701, wit: 200 }, Gang: { aan: false, sterkte: 80 }, "REC-bord": { aan: false } };
Environment.default.vars.set("storage.path", map); Environment.default.vars.set("log.level", process.env.LAMP_LOG ?? "error");
const heet = los ? "Proeflamp" : "Proefbridge";
const node = await ServerNode.create({ id: heet.toLowerCase(), network: { port: los ? 5541 : 5540 }, commissioning: { passcode: los ? 20202023 : 20202021, discriminator: los ? 2560 : 3840 },
    productDescription: { name: heet, deviceType: los ? ExtendedColorLightDevice.deviceType : AggregatorEndpoint.deviceType }, basicInformation: { vendorName: "Proef", productName: heet, nodeLabel: "", serialNumber: heet } });
const thuis = los ? node : new Endpoint(AggregatorEndpoint, { id: "bridge" }); if (!los) await node.add(thuis);
async function lamp(id, naam, soort) {
    const b = stand[naam], begin = { onOff: { onOff: b.aan } };
    if (b.sterkte) begin.levelControl = { currentLevel: b.sterkte };
    if (b.modus) begin.colorControl = { colorMode: b.modus, enhancedColorMode: b.modus, currentX: b.x, currentY: b.y, colorTemperatureMireds: b.wit, startUpColorTemperatureMireds: null, options: { executeIfOff: false }, colorTempPhysicalMinMireds: 153, colorTempPhysicalMaxMireds: 500, coupleColorTempToLevelMinMireds: 153 };
    const e = los ? new Endpoint(soort, { id, ...begin }) : new Endpoint(soort.with(BridgedDeviceBasicInformationServer), { id, bridgedDeviceBasicInformation: { nodeLabel: naam, productName: naam, reachable: true }, ...begin }); await thuis.add(e);
    const zeg = () => { const s = e.state, k = s.colorControl; stand[naam] = { aan: s.onOff.onOff, sterkte: s.levelControl?.currentLevel, modus: k?.colorMode, x: k?.currentX, y: k?.currentY, wit: k?.colorTemperatureMireds }; writeFileSync(bestand, JSON.stringify(stand)); console.log("STAND " + JSON.stringify({ naam, ...stand[naam] })); };
    for (const [groep, wat] of [["onOff", "onOff"], ["levelControl", "currentLevel"], ["colorControl", "currentX"], ["colorControl", "currentY"], ["colorControl", "colorTemperatureMireds"], ["colorControl", "colorMode"]]) e.events[groep]?.[wat + "$Changed"]?.on(zeg);
    return zeg;
}
const lampen = los ? [await lamp("lamp", "Proeflamp", ExtendedColorLightDevice)] : [await lamp("links", "Links", ExtendedColorLightDevice), await lamp("rechts", "Rechts", ExtendedColorLightDevice), await lamp("gang", "Gang", DimmableLightDevice), await lamp("bord", "REC-bord", OnOffPlugInUnitDevice)];
let netten = -1; const tel = () => { try { const n = node.state.operationalCredentials.commissionedFabrics; if (n !== netten) console.log("NETTEN " + (netten = n)); } catch { } }; // hoeveel bedieners kent ze?
await node.start(); console.log("CODE " + (node.state.commissioning.pairingCodes?.manualPairingCode ?? "")); lampen.forEach(z => z()); tel(); setInterval(tel, 500); console.log("KLAAR");
process.stdin.resume(); process.stdin.on("end", () => node.close().then(() => process.exit(0)));
