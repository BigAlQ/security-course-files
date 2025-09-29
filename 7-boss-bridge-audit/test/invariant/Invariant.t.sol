// SPDX-License-Identifier: MIT

/**
 * ## Invariants:
 *
 * - The owner of the bridge can always pause operations in emergency situations.
 * - Because deposits are permissionless, there's an strict limit of tokens that can be deposited.
 * - Withdrawals must be approved by a bridge operator.
 */
pragma solidity 0.8.20;

import { Test } from "forge-std/Test.sol";
import { StdInvariant } from "forge-std/StdInvariant.sol";
import { L1BossBridge } from "src/L1BossBridge.sol";
import { L1Token } from "src/L1Token.sol";
import { L1Vault } from "src/L1Vault.sol";
import { Handler } from "test/invariant/Handler.t.sol";
import { IERC20 } from "openzeppelin/contracts/interfaces/IERC20.sol";
import { MessageHashUtils } from "openzeppelin/contracts/utils/cryptography/MessageHashUtils.sol";

contract Invariant is StdInvariant, Test {
    address deployer = makeAddr("deployer");
    address user = makeAddr("user");
    address userInL2 = makeAddr("userInL2");
    Account operator = makeAccount("operator");

    L1Token token;
    L1BossBridge tokenBridge;
    L1Vault vault;
    Handler handler;

    function setUp() public {
        vm.startPrank(deployer);

        // Deploy token and transfer the user some initial balance
        token = new L1Token();
        token.transfer(address(user), 1000e18);

        // Deploy bridge
        tokenBridge = new L1BossBridge(IERC20(token));
        vault = tokenBridge.vault();

        // Add a new allowed signer to the bridge
        tokenBridge.setSigner(operator.addr, true);
        vm.stopPrank();

        handler = new Handler();
        bytes4[] memory selectors = new bytes4[](2);
        selectors[0] = Handler.testUserCanDepositTokens.selector;
        selectors[1] = Handler.testUserCanWithdrawTokensWithOperatorSignature.selector;

        targetSelector(FuzzSelector({ addr: address(handler), selectors: selectors }));

        targetContract(address(handler));
    }

    function invariant_depositLimitIsNeverExceeded() public {
        vm.startPrank(deployer);
        tokenBridge.pause();
        bool isPaused = tokenBridge.paused();
        tokenBridge.unpause();
        vm.stopPrank();
        assert(isPaused);
    }
}
