#!/bin/sh
# HuiMiao-ak3-splash-map: 仓库机型 -> AK3 内置开机画面素材
# 素材放在 GitHub Release: splash-girl-v1
# 输出: "<asset> <sha256>"；未支持的机型返回 1。
# 由构建流程 source 后调用，不要直接执行。

AK3_SPLASH_RELEASE_TAG="splash-girl-v1"

ak3_splash_info() {
  case "$1" in
    oneplus_11_b) echo "oneplus11_huimiao.splash.img 0583a6ec4415d2ff5c73182eae63290ffa46713f9ab04f72f16fb975c8fc590c" ;;
    oneplus_12_b) echo "oneplus12_huimiao.splash.img ea53c50509f007db623407b3892313fede68fb2b037c141a76cd49449f09b7c4" ;;
    oneplus_13_b) echo "oneplus13_huimiao.splash.img d9b62af67009faeac59944fba1fedd7b81f68e00afab9244634ecd9f2b2fe43a" ;;
    oneplus_13t_b) echo "oneplus13t_huimiao.splash.img cc60caac8fe1a5c0eb5999c46c5a7a06809dae516b9475826280408e65642c8d" ;;
    oneplus_15) echo "oneplus15_huimiao.splash.img ab8164d07f1010dd6ce0f9f9104da4dfd4a2eaea56f9705d872c183b4b879d3d" ;;
    oneplus_15t) echo "oneplus15t_huimiao.splash.img d14eeeaa3dd3cfa537e76b0aa670e7d524cfefee111ac901ca195683a989a4ed" ;;
    oneplus_ace3_b) echo "oneplusace3_huimiao.splash.img b2375ab710d7bf7d68b2821b0165bc8f4082824ebb8eda81dae55b4c1ce5f448" ;;
    oneplus_ace3_pro_b) echo "oneplusace3pro_huimiao.splash.img b5655c120a7edf7662ec1d20e9bc91bccc2e8d999669f233e4d170b0e9c463bf" ;;
    oneplus_ace5_b) echo "oneplusace5_huimiao.splash.img b8607f8e8faf04a422e543061924fae9e5b689e9518495d87d8ae1273735d934" ;;
    oneplus_ace5_pro_b) echo "oneplusace5pro_huimiao.splash.img f0d840e8d504918090c4fa86148f5129ab10d112852e2cb277a78e2ebe88756b" ;;
    oneplus_ace_6) echo "oneplusace6_huimiao.splash.img 7abb41a7040dda928e151349f373184cb9d1b5998bd35bf4a0c7884eba6e8de9" ;;
    oneplus_ace_6t) echo "oneplusace6t_huimiao.splash.img 7811ab3c7c609bc6ae530a83211c778d3759dbe4f918addd823e8fd7d8d29242" ;;
    oneplus_turbo_6) echo "oneplusturbo6_huimiao.splash.img 2d6a223c2788c4d766fe02c428189fe2c002e0ddbd9287b68d0ea99257dc5883" ;;
    oneplus_10_pro_b) echo "oneplus10pro_huimiao.splash.img 3184ee9056cab9f18196d126c9b01f83bb69ddcbb90096d5182756e69dd5fb14" ;;
    oneplus_ace2_b) echo "oneplusace2_huimiao.splash.img 8f86004650e3e945cb5be0b94453b1b5d83638d9bfb807ef0de1700dfbc55e31" ;;
    oneplus_ace2_pro_b) echo "oneplusace2pro_huimiao.splash.img f353938460a9c71598c23bff833e9ba1ab07d4025a61045d898057c8ff68015e" ;;
    oneplus_ace_2v_b) echo "oneplusace2v_huimiao.splash.img e95bfc7606d8a46a854dc8a54397d523db7b23646f00d004597e254d7a70016c" ;;
    oneplus_ace_3v_b) echo "oneplusace3v_huimiao.splash.img eb0eeadc43813d9d243740b3930cc5de0681eed2600e6c981749e8473d3d19ea" ;;
    oneplus_ace5_ultra_b) echo "oneplusace5ultra_huimiao.splash.img 4d3bc048d2f5c8af0950f981a664478e30b0ac2ca992fc79f3b06ac527dc7f21" ;;
    oneplus_ace5_race_b) echo "oneplusace5race_huimiao.splash.img edaf93ad2a37ebf6e11041d5410b0d7e7a3228bdab4213fda3a1187a8ae41225" ;;
    oneplus_ace6_ultra) echo "oneplusace6ultra_huimiao.splash.img eae8abf0ffd85cb7550ae93c87025966ad393b3c2c0a4c328ab52bc3f5c9bc54" ;;
    oneplus_pad_mt6983_b) echo "onepluspad_huimiao.splash.img 244a67bd0b2e4126464b2726d70315d09ed008b47a7e52601fa5067d0843deed" ;;
    oneplus_pad2_b) echo "onepluspad2_huimiao.splash.img a46adc883dfc80e43bb2f13a5246312fe3f4370a011bce4396f2b58d41d4adbf" ;;
    oneplus_pad_2_pro_b) echo "onepluspad2pro_huimiao.splash.img 2152484e898f4b5dad530ae3a52c75e7bf137197556c13b2593a0aadfe988943" ;;
    oneplus_pad_3_pro) echo "onepluspad3pro_huimiao.splash.img 94ed263a286f2c3a6d4f337749b71f165a66319e10b0e0eaf363a3121b73681a" ;;
    oneplus_pad_3_b) echo "onepluspad3_huimiao.splash.img 7cff95fc701f755d173cb1bfaecba7a3eb07fd3eae26f001fdb909a82f58b319" ;;
    oneplus_pad_4) echo "onepluspad4_huimiao.splash.img 6cab6d033877579ece4c2e9100427dc867f63afb2955cfa74c473c038671384d" ;;
    oneplus_pad_pro_b) echo "onepluspadpro_huimiao.splash.img ec3c598d7e2014783e45cd8861cfdc8c318cd8752c4a5c41f1a67544e5710dec" ;;
    oneplus_turbo_6v) echo "oneplusturbo6v_huimiao.splash.img 63886d5cfa02bd1dcb7af48fb226f23c0d89194032432a251b2531cd76ece9d7" ;;
    oneplus_turbo_6x_b) echo "oneplusturbo6x_huimiao.splash.img ad2fe4b768276d26cb1ae1d3b79b5bce2f6fb980b26dd2e8b6e77ee94a9abe0d" ;;
    oneplus_16) echo "oneplus16_huimiao.splash.img ff0f68174a6560b3c4352732e517bccab0f566c3bc1aea7c172906fc820db7af" ;;
    oneplus_16_aosp) echo "oneplus16_huimiao.splash.img ff0f68174a6560b3c4352732e517bccab0f566c3bc1aea7c172906fc820db7af" ;;
    *) return 1 ;;
  esac
}
