// SPDX-License-Identifier: MIT
pragma solidity 0.8.20;

import { Test } from "forge-std/Test.sol";
import { StdInvariant } from "forge-std/StdInvariant.sol";
import { L1BossBridge } from "src/L1BossBridge.sol";
import { L1Token } from "src/L1Token.sol";
import { L1Vault } from "src/L1Vault.sol";
import { IERC20 } from "openzeppelin/contracts/interfaces/IERC20.sol";
import { MessageHashUtils } from "openzeppelin/contracts/utils/cryptography/MessageHashUtils.sol";

contract Handler is Test {
    event Deposit(address from, address to, uint256 amount);

    address deployer = makeAddr("deployer");
    address user = makeAddr("user");
    address userInL2 = makeAddr("userInL2");
    Account operator = makeAccount("operator");

    L1Token token;
    L1BossBridge tokenBridge;
    L1Vault vault;
    Handler handler;

    function setUp(L1Token _token, L1BossBridge _tokenBridge, L1Vault _vault, Handler _handler) public {
        token = _token;
        tokenBridge = _tokenBridge;
        vault = _vault;
        handler = _handler;
    }

    function testUserCanDepositTokens() public {
        vm.startPrank(user);
        uint256 amountToDeposit = token.balanceOf(user) / 10;

        emit log_named_uint("user balance", token.balanceOf(user));
        emit log_named_uint("amountToDeposit", amountToDeposit);
        emit log_named_uint("allowance", token.allowance(user, address(tokenBridge)));
        emit log_named_uint("bridge paused", tokenBridge.paused() ? 1 : 0);

        token.approve(address(tokenBridge), amountToDeposit);

        vm.expectEmit(address(tokenBridge));
        emit Deposit(user, userInL2, amountToDeposit);
        try tokenBridge.depositTokensToL2(user, userInL2, amountToDeposit) {
            // Success
        } catch Error(string memory reason) {
            emit log_string(reason);
        } catch (bytes memory lowLevelData) {
            emit log_bytes(lowLevelData);
        }
        assertEq(token.balanceOf(address(tokenBridge)), 0);
        assertEq(token.balanceOf(address(vault)), amountToDeposit);
        vm.stopPrank();
    }

    function testUserCanWithdrawTokensWithOperatorSignature() public {
        vm.startPrank(user);
        uint256 depositAmount = token.balanceOf(user) / 2;
        uint256 userInitialBalance = token.balanceOf(user);

        token.approve(address(tokenBridge), depositAmount);
        tokenBridge.depositTokensToL2(user, userInL2, depositAmount);

        assertEq(token.balanceOf(address(vault)), depositAmount);
        assertEq(token.balanceOf(address(user)), userInitialBalance - depositAmount);

        (uint8 v, bytes32 r, bytes32 s) = _signMessage(_getTokenWithdrawalMessage(user, depositAmount), operator.key);
        tokenBridge.withdrawTokensToL1(user, depositAmount, v, r, s);

        assertEq(token.balanceOf(address(user)), userInitialBalance);
        assertEq(token.balanceOf(address(vault)), 0);
    }

    function _getTokenWithdrawalMessage(address recipient, uint256 amount) private view returns (bytes memory) {
        return abi.encode(
            address(token), // target
            0, // value
            abi.encodeCall(IERC20.transferFrom, (address(vault), recipient, amount)) // data
        );
    }

    function _signMessage(
        bytes memory message,
        uint256 privateKey
    )
        private
        pure
        returns (uint8 v, bytes32 r, bytes32 s)
    {
        return vm.sign(privateKey, MessageHashUtils.toEthSignedMessageHash(keccak256(message)));
    }
}
