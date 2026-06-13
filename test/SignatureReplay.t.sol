// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import { Test } from "forge-std/Test.sol";

import { SafeDistributor } from "../src/fixed/SafeDistributor.sol";
import { ReplayableDistributor } from "../src/vulnerable/ReplayableDistributor.sol";

contract RejectingRecipient {
    receive() external payable {
        revert();
    }
}

contract SignatureReplayTest is Test {
    uint256 private constant SIGNER_PRIVATE_KEY = 0xA11CE;
    uint256 private constant INVALID_SIGNER_PRIVATE_KEY = 0xB0B;

    address private recipient = makeAddr("recipient");
    address private signer;

    function setUp() public {
        signer = vm.addr(SIGNER_PRIVATE_KEY);
    }

    function testExploitReplaysIdenticalAuthorization() public {
        ReplayableDistributor distributor = new ReplayableDistributor(signer);
        vm.deal(address(distributor), 4 ether);

        bytes32 digest = distributor.claimDigest(recipient, 2 ether);
        bytes memory signature = _sign(SIGNER_PRIVATE_KEY, digest);

        distributor.claim(payable(recipient), 2 ether, signature);
        distributor.claim(payable(recipient), 2 ether, signature);

        assertEq(address(distributor).balance, 0);
        assertEq(recipient.balance, 4 ether);
    }

    function testSafeDistributorRejectsReplayWithConsumedNonce() public {
        SafeDistributor distributor = new SafeDistributor(signer);
        vm.deal(address(distributor), 4 ether);

        uint256 deadline = block.timestamp + 1 days;
        bytes32 digest = distributor.claimDigest(recipient, 2 ether, 0, deadline);
        bytes memory signature = _sign(SIGNER_PRIVATE_KEY, digest);

        distributor.claim(payable(recipient), 2 ether, 0, deadline, signature);

        assertEq(address(distributor).balance, 2 ether);
        assertEq(recipient.balance, 2 ether);
        assertEq(distributor.nonces(recipient), 1);

        vm.expectRevert(abi.encodeWithSelector(SafeDistributor.InvalidNonce.selector, 1, 0));
        distributor.claim(payable(recipient), 2 ether, 0, deadline, signature);

        assertEq(address(distributor).balance, 2 ether);
        assertEq(recipient.balance, 2 ether);
    }

    function testSafeDistributorRejectsIncorrectNonce() public {
        SafeDistributor distributor = new SafeDistributor(signer);
        uint256 deadline = block.timestamp + 1 days;

        vm.expectRevert(abi.encodeWithSelector(SafeDistributor.InvalidNonce.selector, 0, 3));
        distributor.claim(payable(recipient), 2 ether, 3, deadline, "");
    }

    function testSafeDistributorRejectsExpiredAuthorization() public {
        SafeDistributor distributor = new SafeDistributor(signer);
        vm.warp(10 days);
        uint256 deadline = block.timestamp - 1;

        vm.expectRevert(abi.encodeWithSelector(SafeDistributor.AuthorizationExpired.selector, deadline));
        distributor.claim(payable(recipient), 2 ether, 0, deadline, "");
    }

    function testSafeDistributorRejectsInvalidSigner() public {
        SafeDistributor distributor = new SafeDistributor(signer);
        uint256 deadline = block.timestamp + 1 days;
        bytes32 digest = distributor.claimDigest(recipient, 2 ether, 0, deadline);
        bytes memory signature = _sign(INVALID_SIGNER_PRIVATE_KEY, digest);
        address invalidSigner = vm.addr(INVALID_SIGNER_PRIVATE_KEY);

        vm.expectRevert(
            abi.encodeWithSelector(SafeDistributor.InvalidSignature.selector, invalidSigner)
        );
        distributor.claim(payable(recipient), 2 ether, 0, deadline, signature);
    }

    function testSafeDistributorRejectsInsufficientFunding() public {
        SafeDistributor distributor = new SafeDistributor(signer);
        vm.deal(address(distributor), 1 ether);

        uint256 deadline = block.timestamp + 1 days;
        bytes32 digest = distributor.claimDigest(recipient, 2 ether, 0, deadline);
        bytes memory signature = _sign(SIGNER_PRIVATE_KEY, digest);

        vm.expectRevert(
            abi.encodeWithSelector(SafeDistributor.InsufficientFunds.selector, 1 ether, 2 ether)
        );
        distributor.claim(payable(recipient), 2 ether, 0, deadline, signature);
    }

    function testSafeDistributorRollsBackNonceWhenTransferFails() public {
        SafeDistributor distributor = new SafeDistributor(signer);
        RejectingRecipient rejectingRecipient = new RejectingRecipient();
        vm.deal(address(distributor), 2 ether);

        uint256 deadline = block.timestamp + 1 days;
        bytes32 digest =
            distributor.claimDigest(address(rejectingRecipient), 2 ether, 0, deadline);
        bytes memory signature = _sign(SIGNER_PRIVATE_KEY, digest);

        vm.expectRevert(SafeDistributor.TransferFailed.selector);
        distributor.claim(
            payable(address(rejectingRecipient)), 2 ether, 0, deadline, signature
        );

        assertEq(distributor.nonces(address(rejectingRecipient)), 0);
        assertEq(address(distributor).balance, 2 ether);
    }

    function _sign(uint256 privateKey, bytes32 digest) private pure returns (bytes memory) {
        (uint8 v, bytes32 r, bytes32 s) = vm.sign(privateKey, digest);
        return abi.encodePacked(r, s, v);
    }
}
