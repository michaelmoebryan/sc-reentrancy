// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import { Test } from "forge-std/Test.sol";

import { Ownable } from "@openzeppelin/contracts/access/Ownable.sol";

import { SafeTreasury } from "../src/fixed/SafeTreasury.sol";
import { VulnerableTreasury } from "../src/vulnerable/VulnerableTreasury.sol";

contract AccessControlTest is Test {
    address private attacker = makeAddr("attacker");
    address private owner = makeAddr("owner");

    function testExploitAllowsArbitraryCallerToDrainTreasury() public {
        VulnerableTreasury treasury = new VulnerableTreasury();
        vm.deal(address(treasury), 10 ether);

        vm.prank(attacker);
        treasury.withdraw(payable(attacker), 10 ether);

        assertEq(address(treasury).balance, 0);
        assertEq(attacker.balance, 10 ether);
    }

    function testSafeTreasuryRejectsArbitraryCaller() public {
        SafeTreasury treasury = new SafeTreasury(owner);
        vm.deal(address(treasury), 10 ether);

        vm.expectRevert(
            abi.encodeWithSelector(Ownable.OwnableUnauthorizedAccount.selector, attacker)
        );
        vm.prank(attacker);
        treasury.withdraw(payable(attacker), 10 ether);

        assertEq(address(treasury).balance, 10 ether);
        assertEq(attacker.balance, 0);
    }

    function testSafeTreasuryAllowsOwnerWithdrawal() public {
        SafeTreasury treasury = new SafeTreasury(owner);
        vm.deal(address(treasury), 10 ether);

        vm.prank(owner);
        treasury.withdraw(payable(owner), 4 ether);

        assertEq(address(treasury).balance, 6 ether);
        assertEq(owner.balance, 4 ether);
    }
}
