// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import { ECDSA } from "@openzeppelin/contracts/utils/cryptography/ECDSA.sol";
import { EIP712 } from "@openzeppelin/contracts/utils/cryptography/EIP712.sol";

contract SafeDistributor is EIP712 {
    error InvalidAuthorizedSigner();
    error InvalidRecipient();
    error InvalidAmount();
    error InvalidNonce(uint256 expected, uint256 provided);
    error AuthorizationExpired(uint256 deadline);
    error InvalidSignature(address recoveredSigner);
    error InsufficientFunds(uint256 available, uint256 requested);
    error TransferFailed();

    event Funded(address indexed sender, uint256 amount);
    event Claimed(
        address indexed recipient, uint256 amount, uint256 indexed nonce, bytes32 indexed digest
    );

    bytes32 public constant CLAIM_TYPEHASH =
        keccak256("Claim(address recipient,uint256 amount,uint256 nonce,uint256 deadline)");

    address public immutable signer;
    mapping(address recipient => uint256 nonce) public nonces;

    constructor(address authorizedSigner) EIP712("SafeDistributor", "1") {
        if (authorizedSigner == address(0)) revert InvalidAuthorizedSigner();
        signer = authorizedSigner;
    }

    receive() external payable {
        emit Funded(msg.sender, msg.value);
    }

    function claim(
        address payable recipient,
        uint256 amount,
        uint256 nonce,
        uint256 deadline,
        bytes calldata signature
    ) external {
        if (recipient == address(0)) revert InvalidRecipient();
        if (amount == 0) revert InvalidAmount();
        // A small validator-controlled timestamp drift is acceptable for an explicit claim expiry.
        // forge-lint: disable-next-line(block-timestamp)
        if (block.timestamp > deadline) revert AuthorizationExpired(deadline);

        uint256 expectedNonce = nonces[recipient];
        if (nonce != expectedNonce) revert InvalidNonce(expectedNonce, nonce);

        bytes32 digest = claimDigest(recipient, amount, nonce, deadline);
        address recoveredSigner = ECDSA.recover(digest, signature);
        if (recoveredSigner != signer) revert InvalidSignature(recoveredSigner);

        uint256 available = address(this).balance;
        if (available < amount) revert InsufficientFunds(available, amount);

        nonces[recipient] = expectedNonce + 1;

        (bool success,) = recipient.call{ value: amount }("");
        if (!success) revert TransferFailed();

        emit Claimed(recipient, amount, nonce, digest);
    }

    function claimDigest(address recipient, uint256 amount, uint256 nonce, uint256 deadline)
        public
        view
        returns (bytes32)
    {
        bytes32 structHash =
            keccak256(abi.encode(CLAIM_TYPEHASH, recipient, amount, nonce, deadline));
        return _hashTypedDataV4(structHash);
    }

    function domainSeparator() external view returns (bytes32) {
        return _domainSeparatorV4();
    }
}
