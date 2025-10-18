// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

interface ITreasuryHandler {
    struct LiquidityConfig {
        uint256 liquidityFee;
        address liquidityWallet;
        bool autoLiquidityEnabled;
        uint256 minTokensForLiquidity;
    }

    struct LiquidityInfo {
        address uniswapPair;
        address uniswapRouter;
        address token;
    }

    // 事件
    event LiquidityAdded(uint256 tokenAmount, uint256 ethAmount, uint256 liquidity);
    event LiquidityRemoved(uint256 liquidity, uint256 tokenAmount, uint256 ethAmount);
    event LiquidityConfigUpdated(
        uint256 liquidityFee,
        address liquidityWallet,
        bool autoLiquidityEnabled,
        uint256 minTokensForLiquidity
    );

    // 获取流动性配置
    function getLiquidityConfig() external view returns (LiquidityConfig memory);

    // 获取流动性信息
    function getLiquidityInfo() external view returns (LiquidityInfo memory);

    // 添加流动性
    function addLiquidity(uint256 tokenAmount, uint256 ethAmount) external;

    // 移除流动性
    function removeLiquidity(uint256 liquidity) external;

    // 自动添加流动性
    function autoAddLiquidity(uint256 tokenAmount) external;

    // 更新流动性配置
    function setLiquidityConfig(
        uint256 _liquidityFee,
        address _liquidityWallet,
        bool _autoLiquidityEnabled,
        uint256 _minTokensForLiquidity
    ) external;

    // 设置流动性提供者
    function setLiquidityProvider(address account, bool isLP) external;

    // 检查地址是否为流动性提供者
    function isLiquidityProvider(address account) external view returns (bool);
            // 授权合约管理函数
    function authorizeContract(address _contract) external;
    // 撤销合约授权管理函数
    function revokeContract(address _contract) external;

}
