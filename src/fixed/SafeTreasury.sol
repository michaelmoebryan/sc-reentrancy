// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import { Ownable } from "@openzeppelin/contracts/access/Ownable.sol";

contract SafeTreasury is Ownable {
    error InvalidRecipient();
    error InvalidAmount();
    error InsufficientFunds(uint256 available, uint256 requested);
    error TransferFailed();

    event Funded(address indexed sender, uint256 amount);
    event Withdrawn(address indexed caller, address indexed recipient, uint256 amount);

    constructor(address initialOwner) Ownable(initialOwner) { }

    receive() external payable {
        emit Funded(msg.sender, msg.value);
    }

    function withdraw(address payable recipient, uint256 amount) external onlyOwner {
        if (recipient == address(0)) revert InvalidRecipient();
        if (amount == 0) revert InvalidAmount();

        uint256 available = address(this).balance;
        if (available < amount) revert InsufficientFunds(available, amount);

        (bool success,) = recipient.call{ value: amount }("");
        if (!success) revert TransferFailed();

        emit Withdrawn(msg.sender, recipient, amount);
    }
}
