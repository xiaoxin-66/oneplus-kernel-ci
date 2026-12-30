#!/bin/sh
# HuiMiao-ak3-splash-map: 仓库机型 -> AK3 内置开机画面素材
# 素材放在 GitHub Release: splash-girl-v1
# 输出: "<asset> <sha256>"；未支持的机型返回 1。
# 由构建流程 source 后调用，不要直接执行。

AK3_SPLASH_RELEASE_TAG="splash-girl-v1"

ak3_splash_info() {
  case "$1" in
    oneplus_11_b) echo "oneplus11_huimiao.splash.img 89fde8225432f81ab3f12839b6d0386fc08f3a076c13805b92504b23b364087d" ;;
    oneplus_12_b) echo "oneplus12_huimiao.splash.img 1f8745c335a75999c2e737bb7eb924f72214de88e1233a71c9d148c723512d66" ;;
    oneplus_13_b) echo "oneplus13_huimiao.splash.img 0a4d8c9f759d10f8c4e2394d47613d0c9502f3ed6350f6c0655bb9eb2f2c90d9" ;;
    oneplus_13t_b) echo "oneplus13t_huimiao.splash.img 823434188c6da2015be94bb66299694bf5c9ad7075f08063f70597b3a180de13" ;;
    oneplus_15) echo "oneplus15_huimiao.splash.img 1bf213dbdcb360c0fb0346090ab6026ca79c4591959b62bc837e9b31b5f67532" ;;
    oneplus_15t) echo "oneplus15t_huimiao.splash.img ecdd9bfe470247b03c8504bb4b884b4156de43078a60f2c5e12747200e025f15" ;;
    oneplus_ace3_b) echo "oneplusace3_huimiao.splash.img fdcc7f9a2343472c884be187c1b659d25a03cc46b869f9719dd17d11850a1c95" ;;
    oneplus_ace3_pro_b) echo "oneplusace3pro_huimiao.splash.img 01ff9ae1dc13e889bca7d42416236ffe7b24cee536c3aa2f56e0718e55daf8c3" ;;
    oneplus_ace5_b) echo "oneplusace5_huimiao.splash.img 1d964c5f61da18b0dccc3ab51066ed27ae1e9c652638709972009204c8202f15" ;;
    oneplus_ace5_pro_b) echo "oneplusace5pro_huimiao.splash.img 779a94c2e6eae1e53841320b41729973daece8154fbe6d2e5c29d82b5bf0dec9" ;;
    oneplus_ace_6) echo "oneplusace6_huimiao.splash.img b552743825dc5bb869e7e6e4ccf963dac46026588942dbc36fd63a84ae55353d" ;;
    oneplus_ace_6t) echo "oneplusace6t_huimiao.splash.img 87be4a30ecb0f2e853835059bec926ae269affb0502d89f2814bab3cbc2fa239" ;;
    oneplus_turbo_6) echo "oneplusturbo6_huimiao.splash.img 959fd0628974b1b7d8768a5fccde694205483a7b365bee018c1f3a3c8ad01bb5" ;;
    oneplus_10_pro_b) echo "oneplus10pro_huimiao.splash.img 3c8d520a95860edfc6bdb0cabd1c049b7e72dcf160380e92bc53b5db851c4a37" ;;
    oneplus_ace2_b) echo "oneplusace2_huimiao.splash.img 2965dc2d0d93babc74aa55b7f7a2ce68da7495e50a73bc4e60141b67c3c79619" ;;
    oneplus_ace2_pro_b) echo "oneplusace2pro_huimiao.splash.img 4520614152aa085a9941454e57c2f4376bbc834eb1ec52fb6967c865a0d05439" ;;
    oneplus_ace_2v_b) echo "oneplusace2v_huimiao.splash.img 04f39c17a921435440744edbb8210a35256ac443ab25d4a713e62baf29373a71" ;;
    oneplus_ace_3v_b) echo "oneplusace3v_huimiao.splash.img 4d986837ea5d18be4155b2c86387b2006fc9e31a7d7f863a63bf3d05c4d806c9" ;;
    oneplus_ace5_ultra_b) echo "oneplusace5ultra_huimiao.splash.img 04e5f89405731b6a6cad08adc100bf1df43d8812e9cc1cf3a1edca9709cde96b" ;;
    oneplus_ace5_race_b) echo "oneplusace5race_huimiao.splash.img b126d3d3c7614d9fec7d0703c34e60191680d7cc94d8311293b0c652956d17b5" ;;
    oneplus_ace6_ultra) echo "oneplusace6ultra_huimiao.splash.img 18d2367bc0146feb0d581be49236f0339079d71748e6b89d8f678ffc6830c7cf" ;;
    oneplus_pad_mt6983_b) echo "onepluspad_huimiao.splash.img 142be96f1befe1ca331f3329a2e411c376d33d5a810e72942557a305d92f6519" ;;
    oneplus_pad2_b) echo "onepluspad2_huimiao.splash.img cabcbee87ed03e1324d35279fc833610c800f3702396efe2433843a02ac767d0" ;;
    oneplus_pad_2_pro_b) echo "onepluspad2pro_huimiao.splash.img 7a168aa1a6b0061adbaf8274b0e7a6e3f8ac8dd4b4e6ea42bd9c7469f0c9c0b2" ;;
    oneplus_pad_3_pro) echo "onepluspad3pro_huimiao.splash.img bff92dbf969edc32a297fa5d92af1e8c87747c67ceb2415f2b623cd401f57792" ;;
    oneplus_pad_3_b) echo "onepluspad3_huimiao.splash.img fbe306e15ab383aa6fc2c154a28a554d2a6967d12c1f3003a4c2923471e5ee6c" ;;
    oneplus_pad_4) echo "onepluspad4_huimiao.splash.img 59dc7ab50626c43f0c5ed136a5f863f8c6b15d33fe34908571545983b9eda8fb" ;;
    oneplus_pad_pro_b) echo "onepluspadpro_huimiao.splash.img 2a140361dea88f59e3cf0c7a0db6c025b10fa3eca339abb176624439c962e208" ;;
    oneplus_turbo_6v) echo "oneplusturbo6v_huimiao.splash.img ebf04aadcf6bab6a47ff9e8c336dc2187c31b2cb757b552a86f60d0ce6df5268" ;;
    oneplus_turbo_6x_b) echo "oneplusturbo6x_huimiao.splash.img 1566a4a3a90d8f8f8f671aacde97d44a2a48306c3c1e04b6048405c2edb32ea6" ;;
    oneplus_16) echo "oneplus16_huimiao.splash.img 4ce20d773b51220424dd6afa547e47357d3975f08d8f5b06c3c42c85c4fe5c0b" ;;
    oneplus_16_aosp) echo "oneplus16_huimiao.splash.img 4ce20d773b51220424dd6afa547e47357d3975f08d8f5b06c3c42c85c4fe5c0b" ;;
    *) return 1 ;;
  esac
}
