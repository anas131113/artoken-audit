// SPDX-License-Identifier: MIT
pragma solidity 0.8.20;

import {Test, console} from "forge-std/Test.sol";
import {ArtToken} from "../src/ArtToken_vulnerable.sol";
import {Attaquant, AttaquantReentrance} from "../src/ArtToken_Attaquant.sol";
contract VulnerableTest is Test {
    ArtToken market;
    address karim = makeAddr("karim"); // hacker
    address sara = makeAddr("sara");   // artist

    function setUp() public {
        market = new ArtToken();
        vm.deal(address(market), 10 ether);
    }

    // lets this test (the platform owner) receive fees
    receive() external payable {}

    function test_F1_volDesFonds() public {
        vm.prank(karim);
        market.retirerFondsPlateforme();

        assertEq(karim.balance, 10 ether);
        assertEq(address(market).balance, 0);
    }

    function test_F2_vendreOeuvreDesAutres() public {
        vm.prank(sara);
        market.creerOeuvre("art1", 10);

        vm.deal(karim, 1); // 1 wei
        vm.prank(karim);
        market.mettreEnVente(1, 1);
        vm.prank(karim);
        market.acheterOeuvre{value: 1}(1);

        (, address owner,,,,,) = market.oeuvres(1);
        assertEq(owner, karim);
    }

    function test_F3_acheteurPaye() public {
        vm.prank(sara);
        market.creerOeuvre("art1", 10);
        vm.prank(sara);
        market.mettreEnVente(1, 1 ether);

        vm.deal(karim, 1 ether);
        vm.prank(karim);
        market.acheterOeuvre{value: 1 ether}(1);

        console.log("Sara :", sara.balance);
        console.log("Karim:", karim.balance);

        assertEq(karim.balance, 0.85 ether); // buyer got the seller's money
        assertEq(sara.balance, 0.1 ether);   // Sara only got her royalty
    }
        function test_F4_transfertSansDroit() public {
        vm.prank(sara);
        market.creerOeuvre("art1", 10);

        vm.prank(karim);
        market.transfererOeuvre(1, karim);

        (, address owner,,,,,) = market.oeuvres(1);
        assertEq(owner, karim);
    }

    function test_F5_fraisAbusifs() public {
        vm.prank(sara);
        market.creerOeuvre("art1", 10);
        vm.prank(sara);
        market.mettreEnVente(1, 1 ether);

        vm.prank(karim);
        market.modifierFrais(200);

        address dan = makeAddr("dan"); // honest buyer
        vm.deal(dan, 1 ether);
        vm.expectRevert(); // the purchase must fail
        vm.prank(dan);
        market.acheterOeuvre{value: 1 ether}(1);
    }

    function test_F6_volDeLaPlateforme() public {
        vm.prank(karim);
        market.modifierProprietaire(karim);

        vm.prank(sara);
        market.creerOeuvre("art1", 10);
        vm.prank(sara);
        market.mettreEnVente(1, 1 ether);

        address dan = makeAddr("dan");
        vm.deal(dan, 1 ether);
        vm.prank(dan);
        market.acheterOeuvre{value: 1 ether}(1);

        assertEq(karim.balance, 0.05 ether); // Karim got the 5% fee
    }
        function test_F7_redevanceAbusive() public {
        vm.prank(sara);
        market.creerOeuvre("art1", 200);
        vm.prank(sara);
        market.lancerEnchere(1, 0, 1);

        address dan = makeAddr("dan");
        vm.deal(dan, 1 ether);
        vm.prank(dan);
        market.placerOffre{value: 1 ether}(1);

        vm.warp(block.timestamp + 2 hours); // jump in time
        vm.expectRevert();
        market.cloturerEnchere(1);
    }

    function test_F8_enchereBloquee() public {
        vm.prank(sara);
        market.creerOeuvre("art1", 10);
        vm.prank(sara);
        market.lancerEnchere(1, 0, 1);

        Attaquant attaque = new Attaquant(market);
        vm.deal(karim, 1 ether);
        vm.prank(karim);
        attaque.bloquerEnchere{value: 1 ether}(1);

        address dan = makeAddr("dan");
        vm.deal(dan, 2 ether);
        vm.expectRevert(); // Dan cannot outbid
        vm.prank(dan);
        market.placerOffre{value: 2 ether}(1);
    }

    function test_F9_clotureImpossible() public {
        Attaquant attaque = new Attaquant(market);
        attaque.piegerEnchere();

        address dan = makeAddr("dan");
        vm.deal(dan, 1 ether);
        vm.prank(dan);
        market.placerOffre{value: 1 ether}(1);

        vm.warp(block.timestamp + 2 hours);
        vm.expectRevert();
        market.cloturerEnchere(1);

        assertEq(address(market).balance, 11 ether); // Dan's ETH is stuck
    }
        function test_F10_venteePendantEnchere() public {
        vm.prank(sara);
        market.creerOeuvre("art1", 10);
        vm.prank(sara);
        market.lancerEnchere(1, 0, 1);

        address dan = makeAddr("dan");
        vm.deal(dan, 1 ether);
        vm.prank(dan);
        market.placerOffre{value: 1 ether}(1);

        address eve = makeAddr("eve");
        vm.prank(sara);
        market.transfererOeuvre(1, eve); // allowed during the auction

        vm.warp(block.timestamp + 2 hours);
        market.cloturerEnchere(1);

        (, address owner,,,,,) = market.oeuvres(1);
        assertEq(owner, dan); // Eve lost the artwork
    }

    function test_F11_autoEnchere() public {
        vm.prank(sara);
        market.creerOeuvre("art1", 10);
        vm.prank(sara);
        market.lancerEnchere(1, 0, 1);

        vm.deal(sara, 2 ether);
        vm.prank(sara);
        market.placerOffre{value: 2 ether}(1); // bids on her own art

        (, address best,,,) = market.encheres(1);
        assertEq(best, sara);
    }

    function test_F12_reentranceLimitee() public {
        vm.prank(sara);
        market.creerOeuvre("art1", 10);
        vm.prank(sara);
        market.mettreEnVente(1, 1 ether);

        AttaquantReentrance attaque = new AttaquantReentrance(market);
        vm.deal(karim, 1 ether);
        vm.expectRevert(); // transfer() gives too little gas
        vm.prank(karim);
        attaque.acheter{value: 1 ether}();
    }
}