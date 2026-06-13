// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import { ECDSA } from "@openzeppelin/contracts/utils/cryptography/ECDSA.sol";
import { MessageHashUtils } from "@openzeppelin/contracts/utils/cryptography/MessageHashUtils.sol";

contract ReplayableDistributor {
    error InvalidAuthorizedSigner();
    error InvalidRecipient();
    error InvalidAmount();
    error InvalidSignature(address recoveredSigner);
    error InsufficientFunds(uint256 available, uint256 requested);
    error TransferFailed();

    event Funded(address indexed sender, uint256 amount);
    event Claimed(address indexed recipient, uint256 amount, bytes32 indexed digest);

    address public immutable signer;

    constructor(address authorizedSigner) {
        if (authorizedSigner == address(0)) revert InvalidAuthorizedSigner();
        signer = authorizedSigner;
    }

    receive() external payable {
        emit Funded(msg.sender, msg.value);
    }

    function claim(address payable recipient, uint256 amount, bytes calldata signature) external {
        if (recipient == address(0)) revert InvalidRecipient();
        if (amount == 0) revert InvalidAmount();

        bytes32 digest = claimDigest(recipient, amount);
        address recoveredSigner = ECDSA.recover(digest, signature);
        if (recoveredSigner != signer) revert InvalidSignature(recoveredSigner);

        uint256 available = address(this).balance;
        if (available < amount) revert InsufficientFunds(available, amount);

        (bool success,) = recipient.call{ value: amount }("");
        if (!success) revert TransferFailed();

        emit Claimed(recipient, amount, digest);
    }

    function claimDigest(address recipient, uint256 amount) public view returns (bytes32) {
        bytes32 payloadHash = keccak256(abi.encode(address(this), block.chainid, recipient, amount));
        return MessageHashUtils.toEthSignedMessageHash(payloadHash);
    }
}
