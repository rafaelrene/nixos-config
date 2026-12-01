{
  lib,
  stdenvNoCC,
  fetchurl,
  makeWrapper,
  node,
}:
let
  release = lib.importJSON ./release.json;
in
stdenvNoCC.mkDerivation (finalAttrs: {
  pname = "modern-web-guidance";
  inherit (release) version;
  src = fetchurl {
    url = "https://registry.npmjs.org/modern-web-guidance/-/modern-web-guidance-${finalAttrs.version}.tgz";
    hash = release.integrity;
  };

  nativeBuildInputs = [ makeWrapper ];
  dontBuild = true;
  installPhase = ''
    runHook preInstall

    skill="$out/share/workstation-agent-skills/modern-web-guidance"
    mkdir -p "$out/bin" "$skill"
    cp -R skills/modern-web-guidance/. "$skill/"
    cp LICENSE THIRD_PARTY_NOTICES "$skill/"

    sed -i \
      -e '/^## Using npx \/ pnpx$/,/^## / { /^## Using npx \/ pnpx$/d; /^## /!d; }' \
      -e 's/ directly with `npx`/ directly/g' \
      -e 's/npx -y modern-web-guidance@latest/modern-web-guidance/g' \
      "$skill/SKILL.md"
    makeWrapper ${lib.getExe node} "$out/bin/modern-web-guidance" \
      --add-flags "$skill/modern-web.mjs"

    runHook postInstall
  '';

  meta = {
    homepage = "https://developer.chrome.com/docs/modern-web-guidance";
    license = lib.licenses.asl20;
    mainProgram = "modern-web-guidance";
  };
})
