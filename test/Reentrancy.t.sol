// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import { Test } from "forge-std/Test.sol";

import { ReentrancyAttacker } from "../src/attackers/ReentrancyAttacker.sol";
import { SafeVault } from "../src/fixed/SafeVault.sol";
import { VulnerableVault } from "../src/vulnerable/VulnerableVault.sol";

contract ReentrancyTest is Test {
    address private victim = makeAddr("victim");

    function testExploitDrainsVulnerableVault() public {
        VulnerableVault vault = new VulnerableVault();
        ReentrancyAttacker attacker = new ReentrancyAttacker(address(vault));

        vm.deal(victim, 10 ether);
        vm.prank(victim);
        vault.deposit{ value: 10 ether }();

        attacker.attack{ value: 1 ether }();

        assertEq(address(vault).balance, 0);
        assertEq(address(attacker).balance, 11 ether);
        assertEq(vault.balanceOf(victim), 10 ether);
        assertEq(vault.balanceOf(address(attacker)), 0);
    }

    function testSameAttackRevertsAgainstSafeVault() public {
        SafeVault vault = new SafeVault();
        ReentrancyAttacker attacker = new ReentrancyAttacker(address(vault));

        vm.deal(victim, 10 ether);
        vm.prank(victim);
        vault.deposit{ value: 10 ether }();

        vm.expectRevert(SafeVault.TransferFailed.selector);
        attacker.attack{ value: 1 ether }();

        assertEq(address(vault).balance, 10 ether);
        assertEq(address(attacker).balance, 0);
        assertEq(vault.balanceOf(victim), 10 ether);
        assertEq(vault.balanceOf(address(attacker)), 0);
    }
}
