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
    oneplus_16) echo "oneplus16_huimiao.splash.img ff0f68174a6560b3c4352732e517bccab0f566c3bc1aea7c172906fc820db7af" ;;
    oneplus_16_aosp) echo "oneplus16_huimiao.splash.img ff0f68174a6560b3c4352732e517bccab0f566c3bc1aea7c172906fc820db7af" ;;
    *) return 1 ;;
  esac
}
