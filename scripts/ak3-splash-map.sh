#!/bin/sh
# HuiMiao-ak3-splash-map: 仓库机型 -> AK3 内置开机画面素材
# 素材放在 GitHub Release: splash-girl-v1
# 输出: "<asset> <sha256>"；未支持的机型返回 1。
# 由构建流程 source 后调用，不要直接执行。

AK3_SPLASH_RELEASE_TAG="splash-girl-v1"

ak3_splash_info() {
  case "$1" in
    oneplus_11_b) echo "oneplus11_huimiao.splash.img cf57b0faba19cccf55c4955639f41ad8e5951d643ee5cf8176a1a002014226d1" ;;
    oneplus_12_b) echo "oneplus12_huimiao.splash.img c162a8bbffeb9e2c357b019e7c3fd36620649debb32111dce434d5a7bbe21f7c" ;;
    oneplus_13_b) echo "oneplus13_huimiao.splash.img 2e72cb296727709a940d30153e6806dd0c05ffdf65ba784e6222a1d7204948e3" ;;
    oneplus_13t_b) echo "oneplus13t_huimiao.splash.img 3c852809962d895a3e0f8daf99f3518c8850f99a769cd215b9326b367a448e19" ;;
    oneplus_15) echo "oneplus15_huimiao.splash.img 54749625adefc6369523464568885677ec8bce26e9041fa3b60f8965c12edbdd" ;;
    oneplus_15t) echo "oneplus15t_huimiao.splash.img 75b125f76c1e0a10e3a1a9f7fa88bc58c3a2bf1c5e80af8723cf7e8f500fab42" ;;
    oneplus_ace3_b) echo "oneplusace3_huimiao.splash.img 8161c95dd19e9aa1af9362e1cbc30bf0a7f802cfb93f6e1da58d871a34ed6aa3" ;;
    oneplus_ace3_pro_b) echo "oneplusace3pro_huimiao.splash.img bd4e5cb59cbe7a4af2c4fc947911633687fc22e6c29d9ea6a75fe69c3decbf7d" ;;
    oneplus_ace5_b) echo "oneplusace5_huimiao.splash.img 0cd417f61af884afa53565cf4b1b5ae5134f744c7c2c3c003b87d50d5f2f1ddc" ;;
    oneplus_ace5_pro_b) echo "oneplusace5pro_huimiao.splash.img 1db1b3015d809d9a170319255c37cd2710a45da70494489175486a0781f72ffd" ;;
    oneplus_ace_6) echo "oneplusace6_huimiao.splash.img d317f9c568bebfa8f7a0292b0b0b5c1a50cfca2a31427df17c2328f3bf82e4b1" ;;
    oneplus_ace_6t) echo "oneplusace6t_huimiao.splash.img 31dc3118f234e9c9857ba179e44cf420c3f00c00e08ef024434a502334cf76d7" ;;
    oneplus_turbo_6) echo "oneplusturbo6_huimiao.splash.img ae45bd45ff8ebc3049a42b21ccdbb0bc3edd886c1c32e4abdab2e171d98f6fd0" ;;
    oneplus_10_pro_b) echo "oneplus10pro_huimiao.splash.img e7c1212e79c9421acb72c32da24a68183d6a8dcaf3514cc0e20132c30090f5b3" ;;
    oneplus_ace2_b) echo "oneplusace2_huimiao.splash.img b5ccbd35354399b8f099c955fc4f295a717ee650e691c9448461104b6b7ce435" ;;
    oneplus_ace2_pro_b) echo "oneplusace2pro_huimiao.splash.img 8aac1c26ec89e80ce758cf4544e083c91875c684e33fcbfe5f5a2416c596ea04" ;;
    oneplus_ace_2v_b) echo "oneplusace2v_huimiao.splash.img 365aa072231cade450a07fd320674a3c6566988b0f95b13168649f9c60d3d16b" ;;
    oneplus_ace_3v_b) echo "oneplusace3v_huimiao.splash.img e782f880d235303283e7ae6a1901608ce8244edd25e5032c500c6e2d1a19d9ce" ;;
    oneplus_ace5_ultra_b) echo "oneplusace5ultra_huimiao.splash.img e8449819e1d0f63adbefaf8c9287762069c6f03460c211be7e4ca7d40ee0fec7" ;;
    oneplus_ace5_race_b) echo "oneplusace5race_huimiao.splash.img 323ff75c3cc0bd07f764e5f4c1b70148f3b7714ad7cd33af550c0baf83d175d8" ;;
    oneplus_ace6_ultra) echo "oneplusace6ultra_huimiao.splash.img 39b070a335e6d55638042f73edf0ac8934806bf888d58dab3ec02a7536f35537" ;;
    oneplus_pad_mt6983_b) echo "onepluspad_huimiao.splash.img e45548cc6698a58c715e5d553a150f2f453282fa88c30e238c01dbd09ffde476" ;;
    oneplus_pad2_b) echo "onepluspad2_huimiao.splash.img 9a8bff5b452466d93b517117ee474164468a82dbb78524c064c847502f90ac09" ;;
    oneplus_pad_2_pro_b) echo "onepluspad2pro_huimiao.splash.img fa2818a6935323d0e2cdf75a853355591beeb2fb178b03c28fb5c55dcf9f7eb2" ;;
    oneplus_pad_3_pro) echo "onepluspad3pro_huimiao.splash.img f43214b807bdfca80ab748c005f6151c03489785495526de330db7e64e2eb55a" ;;
    oneplus_pad_3_b) echo "onepluspad3_huimiao.splash.img f923d49dd41d1bbd7d9d66d17826285cb87670d9ff4afe42ae0aeab606be73d0" ;;
    oneplus_pad_4) echo "onepluspad4_huimiao.splash.img 28e02f05c0ca47d237d3b3e00b4171a36ea68f8dc8adc18a7812b6400b081ada" ;;
    oneplus_pad_pro_b) echo "onepluspadpro_huimiao.splash.img 523b4a8e14502837b82090e6cb40cd6dbfd75eec721a3ca02b81d01c9da2fa44" ;;
    oneplus_turbo_6v) echo "oneplusturbo6v_huimiao.splash.img 9566e7c6f61e6eb022225967b0157f99e1c22c946fbbc578f9dedd4f25bfb524" ;;
    oneplus_turbo_6x_b) echo "oneplusturbo6x_huimiao.splash.img 600995a07edd3fe4dfd61a3f9841882c8183834845f522c63079e1a19bedf11e" ;;
    oneplus_16) echo "oneplus16_huimiao.splash.img ac439b49911fa9f4f38939edcfa79ee15ab95f1b39fbaee96339639cef98d3c6" ;;
    oneplus_16_aosp) echo "oneplus16_huimiao.splash.img ac439b49911fa9f4f38939edcfa79ee15ab95f1b39fbaee96339639cef98d3c6" ;;
    *) return 1 ;;
  esac
}
