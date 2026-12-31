#!/bin/sh
# HuiMiao-ak3-splash-map: 仓库机型 -> AK3 内置开机画面素材
# 素材放在 GitHub Release: splash-girl-v1
# 输出: "<asset> <sha256>"；未支持的机型返回 1。
# 由构建流程 source 后调用，不要直接执行。

AK3_SPLASH_RELEASE_TAG="splash-girl-v1"

ak3_splash_info() {
  case "$1" in
    oneplus_11_b) echo "oneplus11_huimiao.splash.img 5fc2a2f271eef18e2a0d568f57b6edb08343596d1cb7e9f5c00ac7feca09f2f8" ;;
    oneplus_12_b) echo "oneplus12_huimiao.splash.img 67f1f277d0717c30034fd51038bdd769f6e7e5b6c0f2ddd728394f8bc44e454b" ;;
    oneplus_13_b) echo "oneplus13_huimiao.splash.img 25cadfcbbbb16007113659fa6c749ae185d763f0aa30ea45613e56d4ef9ec7ad" ;;
    oneplus_13t_b) echo "oneplus13t_huimiao.splash.img 5b89b0d08b481a4c4f151662e390eaef0a47408e1d44f5347c31a364cf69df98" ;;
    oneplus_15) echo "oneplus15_huimiao.splash.img eb3f0ded999ffdb738bc610af2c1be6824293c14d5a9986dfe181ffe895f638e" ;;
    oneplus_15t) echo "oneplus15t_huimiao.splash.img 3bf6e8777b92d319374bff8f2de5d5da1430fc2c486c0e8f1b6d5e157cac52f7" ;;
    oneplus_ace3_b) echo "oneplusace3_huimiao.splash.img 9accd6937189b363c5b60e7beb881d4da03edc004b15b9c5b48ab92b08650487" ;;
    oneplus_ace3_pro_b) echo "oneplusace3pro_huimiao.splash.img c4b9a4f34b8ed0dfef2168245345e97b3eddd43b63e5c99b2e30d5d6c888f106" ;;
    oneplus_ace5_b) echo "oneplusace5_huimiao.splash.img 90f1eef4f68346d68ed29e632a9a0a75491f4d0188f6f37ef527cce53f32c30b" ;;
    oneplus_ace5_pro_b) echo "oneplusace5pro_huimiao.splash.img 1574aaaff924666ba2026ba40f662623e496b2f40259dc9ab693982babaaf42d" ;;
    oneplus_ace_6) echo "oneplusace6_huimiao.splash.img 081ac7e6f84707e1dcf5cb189e0ef95f8cb4942fa773b676d123fb6f5dc223df" ;;
    oneplus_ace_6t) echo "oneplusace6t_huimiao.splash.img 37e94fe509a3f1c5cd397e3134838d8788ff245116e874046bc8375d7d8207a1" ;;
    oneplus_turbo_6) echo "oneplusturbo6_huimiao.splash.img 2e894edd5398d4cd899c237c94813b81beba56ac65ab4b4f96267d4bb95ea42d" ;;
    oneplus_10_pro_b) echo "oneplus10pro_huimiao.splash.img d04027ef6aa58cf12dac3df5ec968774641286a0f67b6c15b86cac9d70f4004c" ;;
    oneplus_ace2_b) echo "oneplusace2_huimiao.splash.img 233290dded0c0a5fa4eb4ec481fade56485799158b68c978facccd44087e3ca8" ;;
    oneplus_ace2_pro_b) echo "oneplusace2pro_huimiao.splash.img a827bbbc064972d643419687f67997666c22adbb4f469102e4458674c35a0105" ;;
    oneplus_ace_2v_b) echo "oneplusace2v_huimiao.splash.img bae00579eb3a6bacc3823920eea8001a666af8a536b08efc0dec9aa3a0acdb28" ;;
    oneplus_ace_3v_b) echo "oneplusace3v_huimiao.splash.img b53e0e939c82f8722838552f44a692091df3cc4d52633c78dd79753d5a72f120" ;;
    oneplus_ace5_ultra_b) echo "oneplusace5ultra_huimiao.splash.img 73f9a8f6d00daa3069b9757699a9f621761516f3f7b750ec822ba8d6fc8f1b49" ;;
    oneplus_ace5_race_b) echo "oneplusace5race_huimiao.splash.img 827563b60383608327a03bdb12737db2aa0cd4aaa311e036bc833aeafdc85c90" ;;
    oneplus_ace6_ultra) echo "oneplusace6ultra_huimiao.splash.img 0b43bc087126fe6e3133130da655f4cbc7460c7d49cc92512cbc589b3f3fab9f" ;;
    oneplus_pad_mt6983_b) echo "onepluspad_huimiao.splash.img 8ee5cbb977ba04de6fb0b18b11c752796d25f6183f077063be6ddd79bb0e99ce" ;;
    oneplus_pad2_b) echo "onepluspad2_huimiao.splash.img 6ee83d35dbc34cee24105a336fd505752132fd7707c2e2d7106243d403106a47" ;;
    oneplus_pad2_mt6991_b) echo "onepluspad2_huimiao.splash.img 6ee83d35dbc34cee24105a336fd505752132fd7707c2e2d7106243d403106a47" ;;
    oneplus_pad_2_pro_b) echo "onepluspad2pro_huimiao.splash.img 8eb809ac09f60b5e1f4b9a5768ea2517d6d05a0043788887ee25ab5458a4c8cf" ;;
    oneplus_pad_3_pro) echo "onepluspad3pro_huimiao.splash.img 20c3d1453de642eab30c5733755256fbce91cb1055c23973f5d71246aadca571" ;;
    oneplus_pad_3_b) echo "onepluspad3_huimiao.splash.img 808001d9241ef5601e22849f35e92d873aabdc53fbfeb0575e01b49ebb3932ce" ;;
    oneplus_pad_4) echo "onepluspad4_huimiao.splash.img ea5658db20976b26fe7576814664512c694b7b603dd9cd347e0fcb931b582279" ;;
    oneplus_pad_pro_b) echo "onepluspadpro_huimiao.splash.img 2dca5e5715c9309a708649c1da3ecf5399036810efba43e02cdb468c21b5d09f" ;;
    oneplus_turbo_6v) echo "oneplusturbo6v_huimiao.splash.img b01f4e7d1ff9f8e7785d01a52add2adae1c3448eb2254db20906fda2bfce2da6" ;;
    oneplus_turbo_6x_b) echo "oneplusturbo6x_huimiao.splash.img 92c9c47433099b7de9e93335d5ab8373d1e4f7624940c73968dfe76463696805" ;;
    oneplus_16) echo "oneplus16_huimiao.splash.img 5e95882ea37090d810aa7f11d184f4c5848d10f4d3974e7cfeffc4f3821da65e" ;;
    oneplus_16_aosp) echo "oneplus16_huimiao.splash.img 5e95882ea37090d810aa7f11d184f4c5848d10f4d3974e7cfeffc4f3821da65e" ;;
    *) return 1 ;;
  esac
}
