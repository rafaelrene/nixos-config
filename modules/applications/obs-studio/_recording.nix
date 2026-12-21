{
  pkgs,
  home,
  hostName,
}:
let
  mac = pkgs.stdenv.hostPlatform.isDarwin;
  proserpina = hostName == "Proserpina";
  point = x: y: { inherit x y; };
  canvas = point 1920 1080;
  mix = 1;
  voice = 2;
  desktop = 4;
  # ScreenCaptureKit and some cameras also supply audio. Only the dedicated
  # System Audio and Microphone sources should reach the recording.
  video = name: id: settings: {
    inherit name id settings;
    muted = true;
    mixers = 0;
    private_settings.mixer_hidden = true;
  };
  # The separate PipeWire source types give each picker just its intended targets.
  display = video "Display Capture" (
    if mac then "screen_capture" else "pipewire-desktop-capture-source"
  ) (pkgs.lib.optionalAttrs mac { hide_obs = true; });
  window = video "Window Capture" (
    if mac then "screen_capture" else "pipewire-window-capture-source"
  ) (pkgs.lib.optionalAttrs mac { type = 1; });
  camera = video "Webcam" (if mac then "macos-avcapture" else "v4l2_input") { };
  microphone = {
    name = "Microphone";
    id = if mac then "coreaudio_input_capture" else "pulse_input_capture";
    settings.device_id = "default";
    muted = true;
    mixers = mix + voice;
    filters = [
      {
        name = "Voice compressor";
        id = "compressor_filter";
        settings = {
          ratio = 3.0;
          threshold = if proserpina then -33.0 else -18.0;
          output_gain = if proserpina then 16.0 else 0.0;
          attack_time = 3;
          release_time = 100;
        };
      }
      {
        name = "Voice limiter";
        id = "limiter_filter";
        settings.threshold = -3.0;
      }
    ];
  };
  audio = {
    name = "System Audio";
    id = if mac then "sck_audio_capture" else "pulse_output_capture";
    mixers = mix + desktop;
    volume = 0.15625;
    filters = [
      {
        name = "Voice ducking";
        id = "compressor_filter";
        settings = {
          sidechain_source = microphone.name;
          ratio = 6.0;
          threshold = -38.0;
          attack_time = 12;
          release_time = 600;
          output_gain = 0.0;
        };
      }
    ];
  };
  # OBS scales inside the bounds without stretching. Each scene owns its
  # crop and visibility, even when it shares the underlying capture device.
  fit = source: {
    inherit (source) name;
    visible = true;
    pos = point 0 0;
    scale = point 1 1;
    bounds = canvas;
    bounds_type = 2;
  };
  overlay = fit camera // {
    visible = false;
    bounds = point 384 216;
    pos = point 1504 832;
  };
  scene = name: key: source: crop: {
    inherit name;
    id = "scene";
    hotkeys."OBSBasic.SelectScene" = [
      {
        control = true;
        alt = true;
        key = "OBS_KEY_${key}";
      }
    ];
    settings.items = [
      {
        inherit (audio) name;
        visible = true;
      }
      (fit source // crop)
      overlay
    ];
  };
  scenes = [
    (scene "Full Display" "1" display { })
    (scene "Window" "2" window { })
    (scene "Region" "3" display {
      crop_left = 320;
      crop_right = 320;
      crop_top = 180;
      crop_bottom = 180;
    })
  ];
  collection = {
    name = "Recording";
    version = 2;
    resolution = canvas;
    current_scene = "Full Display";
    current_program_scene = "Full Display";
    current_transition = "Cut";
    scene_order = map (s: { inherit (s) name; }) scenes;
    AuxAudioDevice1 = microphone;
    sources = [
      display
      window
      camera
      audio
    ]
    ++ scenes;
  };
in
{
  "basic/scenes/Recording.json" = pkgs.writeText "obs-recording.json" (builtins.toJSON collection);
  "basic/profiles/Recording/basic.ini" = pkgs.writeText "obs-basic.ini" ''
    [General]
    Name=Recording

    [SimpleOutput]
    FilePath=${home}/${if mac then "Movies" else "Videos"}
    RecFormat2=hybrid_mp4
    RecQuality=Small
    RecEncoder=${if mac then "apple_h264" else "x264"}
    RecAudioEncoder=aac
    RecTracks=${toString (mix + voice + desktop)}

    [Video]
    BaseCX=${toString canvas.x}
    BaseCY=${toString canvas.y}
    OutputCX=${toString canvas.x}
    OutputCY=${toString canvas.y}
    FPSCommon=30

    [Audio]
    SampleRate=48000
    ChannelSetup=Stereo
  '';
  "user.ini" = pkgs.writeText "obs-user.ini" ''
    [General]
    FirstRun=true

    [Basic]
    Profile=Recording
    ProfileDir=Recording
    SceneCollection=Recording
    SceneCollectionFile=Recording.json
  '';
}
